'use strict';

const http = require('http');
const crypto = require('crypto');
const { WebSocketServer } = require('ws');

const PORT = Number(process.env.PORT || 8080);
const COLORS = ['red', 'green', 'yellow', 'blue'];
const START_INDEX = { red: 0, green: 13, yellow: 26, blue: 39 };
const SAFE_TRACK = new Set([0, 8, 13, 21, 26, 34, 39, 47]);

/** @type {Map<string, Room>} */
const rooms = new Map();

function randomCode(len = 6) {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  let out = '';
  for (let i = 0; i < len; i++) {
    out += chars[crypto.randomInt(chars.length)];
  }
  return out;
}

function defaultRules() {
  return {
    safeStarsEnabled: true,
    tripleSixForfeit: true,
    captureBonusRoll: true,
    finishBonusRoll: true,
    blockadesEnabled: false,
    quickStart: false,
  };
}

function createInitialGameState(lobby) {
  const active = lobby.seats.filter((s) => s.kind !== 'empty');
  const tokens = {};
  for (const c of COLORS) {
    const isActive = active.some((s) => s.color === c);
    tokens[c] = [0, 1, 2, 3].map((id) => ({
      color: c,
      id,
      step: lobby.rules.quickStart && isActive && id === 0 ? 0 : -1,
    }));
  }
  return {
    seats: lobby.seats,
    tokens,
    currentTurn: active[0].color,
    phase: 'waitingForRoll',
    lastDiceValue: null,
    consecutiveSixes: 0,
    rankings: [],
    rules: lobby.rules,
    turnNumber: 1,
    capturesByRed: 0,
    capturesByGreen: 0,
    capturesByYellow: 0,
    capturesByBlue: 0,
    sixesRolled: { red: 0, green: 0, yellow: 0, blue: 0 },
    lastEventMessage: `${active[0].name} rolls first!`,
    version: 1,
  };
}

function seatFor(state, color) {
  return state.seats.find((s) => s.color === color) || state.seats[0];
}

function hasOpponentBlockade(state, mover, trackIdx) {
  if (!state.rules.blockadesEnabled) return false;
  for (const seat of state.seats) {
    if (seat.kind === 'empty' || seat.color === mover) continue;
    const count = state.tokens[seat.color].filter(
      (t) => t.step >= 0 && t.step <= 50 && (START_INDEX[seat.color] + t.step) % 52 === trackIdx
    ).length;
    if (count >= 2) return true;
  }
  return false;
}

function legalTokenIds(state, color, dice) {
  const out = [];
  for (const tok of state.tokens[color]) {
    if (tok.step === 56) continue;
    if (tok.step === -1) {
      if (dice !== 6) continue;
      if (hasOpponentBlockade(state, color, START_INDEX[color])) continue;
      out.push(tok.id);
      continue;
    }
    const target = tok.step + dice;
    if (target > 56) continue;
    if (state.rules.blockadesEnabled) {
      let blocked = false;
      const limit = Math.min(target, 50);
      for (let s = tok.step + 1; s <= limit; s++) {
        if (hasOpponentBlockade(state, color, (START_INDEX[color] + s) % 52)) {
          blocked = true;
          break;
        }
      }
      if (blocked) continue;
    }
    out.push(tok.id);
  }
  return out;
}

function nextActiveColor(state, from) {
  const idx = COLORS.indexOf(from);
  for (let offset = 1; offset <= 4; offset++) {
    const c = COLORS[(idx + offset) % 4];
    const seat = seatFor(state, c);
    if (seat.kind !== 'empty' && !state.rankings.includes(c)) return c;
  }
  return from;
}

function applyRoll(state) {
  if (state.phase !== 'waitingForRoll') return false;
  const value = crypto.randomInt(1, 7);
  const color = state.currentTurn;
  const name = seatFor(state, color).name;
  const nextSixes = value === 6 ? state.consecutiveSixes + 1 : 0;
  if (value === 6) state.sixesRolled[color] = (state.sixesRolled[color] || 0) + 1;
  state.lastDiceValue = value;
  state.version++;

  if (state.rules.tripleSixForfeit && nextSixes >= 3) {
    state.consecutiveSixes = 0;
    state.currentTurn = nextActiveColor(state, color);
    state.phase = 'waitingForRoll';
    state.turnNumber++;
    state.lastEventMessage = `${name} rolled three 6s! Turn forfeited.`;
    return true;
  }

  const legal = legalTokenIds(state, color, value);
  if (legal.length === 0) {
    state.consecutiveSixes = 0;
    state.currentTurn = nextActiveColor(state, color);
    state.phase = 'waitingForRoll';
    state.turnNumber++;
    state.lastEventMessage = `${name} rolled ${value} — no legal moves.`;
    return true;
  }

  state.consecutiveSixes = nextSixes;
  state.phase = 'waitingForMove';
  state.lastEventMessage = `${name} rolled ${value}!`;
  return true;
}

function applyMove(state, tokenId) {
  if (state.phase !== 'waitingForMove' || state.lastDiceValue == null) return false;
  const color = state.currentTurn;
  const dice = state.lastDiceValue;
  if (!legalTokenIds(state, color, dice).includes(tokenId)) return false;

  const token = state.tokens[color].find((t) => t.id === tokenId);
  if (!token) return false;

  const exitedYard = token.step === -1;
  const toStep = exitedYard ? 0 : token.step + dice;
  token.step = toStep;

  let captures = 0;
  if (toStep >= 0 && toStep <= 50) {
    const destTrack = (START_INDEX[color] + toStep) % 52;
    const isSafe = state.rules.safeStarsEnabled && SAFE_TRACK.has(destTrack);
    if (!isSafe) {
      for (const seat of state.seats) {
        if (seat.kind === 'empty' || seat.color === color) continue;
        for (const opp of state.tokens[seat.color]) {
          if (opp.step >= 0 && opp.step <= 50 && (START_INDEX[seat.color] + opp.step) % 52 === destTrack) {
            opp.step = -1;
            captures++;
          }
        }
      }
    }
  }

  if (captures > 0) {
    if (color === 'red') state.capturesByRed += captures;
    if (color === 'green') state.capturesByGreen += captures;
    if (color === 'yellow') state.capturesByYellow += captures;
    if (color === 'blue') state.capturesByBlue += captures;
  }

  const allHome = state.tokens[color].every((t) => t.step === 56);
  if (allHome && !state.rankings.includes(color)) state.rankings.push(color);

  const activeColors = state.seats.filter((s) => s.kind !== 'empty').map((s) => s.color);
  const remaining = activeColors.filter((c) => !state.rankings.includes(c));
  const name = seatFor(state, color).name;

  if (remaining.length <= 1) {
    for (const c of remaining) {
      if (!state.rankings.includes(c)) state.rankings.push(c);
    }
    state.phase = 'gameOver';
    state.lastEventMessage = `${seatFor(state, state.rankings[0]).name} wins!`;
  } else {
    const bonus =
      !allHome &&
      (dice === 6 ||
        (captures > 0 && state.rules.captureBonusRoll) ||
        (toStep === 56 && state.rules.finishBonusRoll));
    state.phase = 'waitingForRoll';
    state.currentTurn = bonus ? color : nextActiveColor(state, color);
    if (!bonus) state.turnNumber++;
    if (!(bonus && dice === 6)) state.consecutiveSixes = 0;
    state.lastEventMessage = captures > 0
      ? `${name} captured ${captures} token(s)! Bonus roll!`
      : toStep === 56
      ? `${name} brought a token home!`
      : bonus
      ? `${name} gets a bonus roll!`
      : `${name} moved.`;
  }

  state.version++;
  return true;
}

function sendJson(ws, obj) {
  if (ws.readyState === 1) ws.send(JSON.stringify(obj));
}

function broadcast(room, msg, excludePeerId = null) {
  const raw = JSON.stringify(msg);
  for (const [pid, client] of room.clients.entries()) {
    if (pid === excludePeerId) continue;
    if (client.readyState === 1) client.send(raw);
  }
}

const server = http.createServer((req, res) => {
  if (req.url === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, rooms: rooms.size }));
    return;
  }
  res.writeHead(200, { 'Content-Type': 'text/plain' });
  res.end('Friends Ludo Online Relay Server is running.');
});

const wss = new WebSocketServer({ server });

wss.on('connection', (ws) => {
  let boundRoom = null;
  let boundPeerId = null;

  ws.on('message', (buf) => {
    let env;
    try {
      env = JSON.parse(buf.toString());
    } catch {
      return;
    }
    const { type, senderId, payload = {} } = env;

    if (type === 'ping') {
      sendJson(ws, { type: 'pong', payload: {} });
      return;
    }

    if (type === 'create_room') {
      let code = randomCode(6);
      while (rooms.has(code)) code = randomCode(6);
      const peerId = senderId || `p_${crypto.randomBytes(4).toString('hex')}`;
      const name = String(payload.name || 'Host').trim().slice(0, 20) || 'Host';

      const room = {
        code,
        hostId: peerId,
        clients: new Map([[peerId, ws]]),
        peerNames: new Map([[peerId, name]]),
        peerColors: new Map([[peerId, 'red']]),
        lobby: {
          roomCode: code,
          hostId: peerId,
          seats: COLORS.map((c) =>
            c === 'red'
              ? { color: c, name, kind: 'human', aiDifficulty: 'medium', peerId, isReady: true, isConnected: true }
              : { color: c, name: `${c[0].toUpperCase()}${c.slice(1)} Slot`, kind: 'empty', aiDifficulty: 'medium', peerId: null, isReady: false, isConnected: true }
          ),
          rules: defaultRules(),
          started: false,
        },
        state: null,
        updatedAt: Date.now(),
      };
      rooms.set(code, room);
      boundRoom = room;
      boundPeerId = peerId;

      sendJson(ws, {
        type: 'room_created',
        roomCode: code,
        senderId: 'server',
        payload: { yourPeerId: peerId, yourColor: 'red', lobby: room.lobby },
      });
      return;
    }

    if (type === 'join_room') {
      const code = String(payload.roomCode || env.roomCode || '').trim().toUpperCase();
      const room = rooms.get(code);
      if (!room) {
        sendJson(ws, { type: 'error', payload: { message: `Room ${code} not found.` } });
        return;
      }
      const peerId = senderId || `p_${crypto.randomBytes(4).toString('hex')}`;
      const name = String(payload.name || 'Friend').trim().slice(0, 20) || 'Friend';

      let assignedColor = null;
      const existingSeat = room.lobby.seats.find((s) => s.peerId === peerId);
      if (existingSeat) {
        existingSeat.isConnected = true;
        existingSeat.name = name;
        assignedColor = existingSeat.color;
      } else if (!room.lobby.started) {
        const empty = room.lobby.seats.find((s) => s.kind === 'empty');
        if (!empty) {
          sendJson(ws, { type: 'error', payload: { message: 'Room is full (4/4).' } });
          return;
        }
        empty.kind = 'human';
        empty.name = name;
        empty.peerId = peerId;
        empty.isReady = false;
        empty.isConnected = true;
        assignedColor = empty.color;
      } else {
        sendJson(ws, { type: 'error', payload: { message: 'Match already started.' } });
        return;
      }

      room.clients.set(peerId, ws);
      room.peerNames.set(peerId, name);
      room.peerColors.set(peerId, assignedColor);
      room.updatedAt = Date.now();
      boundRoom = room;
      boundPeerId = peerId;

      sendJson(ws, {
        type: 'joined',
        roomCode: code,
        senderId: 'server',
        payload: {
          yourPeerId: peerId,
          yourColor: assignedColor,
          lobby: room.lobby,
          ...(room.state ? { state: room.state } : {}),
        },
      });
      broadcast(room, { type: 'lobby', roomCode: code, payload: { lobby: room.lobby } });
      broadcast(room, {
        type: 'chat',
        roomCode: code,
        senderId: 'system',
        payload: {
          id: `sys_${Date.now()}`,
          senderId: 'system',
          senderName: 'System',
          text: `${name} joined the room!`,
          isSystem: true,
          timestamp: new Date().toISOString(),
        },
      });
      return;
    }

    if (!boundRoom || !boundPeerId) return;
    boundRoom.updatedAt = Date.now();

    if (type === 'toggle_bot' && boundPeerId === boundRoom.hostId && !boundRoom.lobby.started) {
      const seat = boundRoom.lobby.seats.find((s) => s.color === payload.color);
      if (seat && seat.kind !== 'human') {
        if (seat.kind === 'empty') {
          seat.kind = 'ai';
          seat.name = `${seat.color[0].toUpperCase()}${seat.color.slice(1)} Bot`;
          seat.isReady = true;
        } else {
          seat.kind = 'empty';
          seat.name = `${seat.color[0].toUpperCase()}${seat.color.slice(1)} Slot`;
          seat.isReady = false;
        }
        broadcast(boundRoom, { type: 'lobby', roomCode: boundRoom.code, payload: { lobby: boundRoom.lobby } });
      }
      return;
    }

    if (type === 'pick_color' && !boundRoom.lobby.started) {
      const desired = String(payload.color || '').toLowerCase();
      const currentIdx = boundRoom.lobby.seats.findIndex((s) => s.peerId === boundPeerId);
      const targetIdx = boundRoom.lobby.seats.findIndex((s) => s.color === desired);
      if (currentIdx >= 0 && targetIdx >= 0 && currentIdx !== targetIdx) {
        const targetSeat = boundRoom.lobby.seats[targetIdx];
        if (targetSeat.kind !== 'human') {
          const moving = boundRoom.lobby.seats[currentIdx];
          const oldColor = moving.color;
          boundRoom.lobby.seats[targetIdx] = { ...moving, color: desired };
          if (targetSeat.kind === 'ai') {
            const label = oldColor[0].toUpperCase() + oldColor.slice(1);
            boundRoom.lobby.seats[currentIdx] = {
              ...targetSeat,
              color: oldColor,
              name: `${label} Bot`,
            };
          } else {
            const label = oldColor[0].toUpperCase() + oldColor.slice(1);
            boundRoom.lobby.seats[currentIdx] = {
              color: oldColor,
              name: `${label} Slot`,
              kind: 'empty',
              aiDifficulty: 'medium',
              peerId: null,
              isReady: false,
              isConnected: true,
            };
          }
          boundRoom.peerColors.set(boundPeerId, desired);
          broadcast(boundRoom, { type: 'lobby', roomCode: boundRoom.code, payload: { lobby: boundRoom.lobby } });
        }
      }
      return;
    }

    if (type === 'update_rules' && boundPeerId === boundRoom.hostId && !boundRoom.lobby.started) {
      boundRoom.lobby.rules = { ...defaultRules(), ...(payload.rules || {}) };
      broadcast(boundRoom, { type: 'lobby', roomCode: boundRoom.code, payload: { lobby: boundRoom.lobby } });
      return;
    }

    if (type === 'start_game' && boundPeerId === boundRoom.hostId && !boundRoom.lobby.started) {
      const activeCount = boundRoom.lobby.seats.filter((s) => s.kind !== 'empty').length;
      if (activeCount < 2) return;
      boundRoom.lobby.started = true;
      boundRoom.state = createInitialGameState(boundRoom.lobby);
      broadcast(boundRoom, { type: 'lobby', roomCode: boundRoom.code, payload: { lobby: boundRoom.lobby } });
      broadcast(boundRoom, { type: 'state', roomCode: boundRoom.code, payload: { state: boundRoom.state } });
      return;
    }

    if (type === 'roll_request' && boundRoom.state) {
      const seat = seatFor(boundRoom.state, boundRoom.state.currentTurn);
      const allowed = seat.kind === 'ai' ? boundPeerId === boundRoom.hostId : seat.peerId === boundPeerId;
      if (allowed && applyRoll(boundRoom.state)) {
        broadcast(boundRoom, { type: 'state', roomCode: boundRoom.code, payload: { state: boundRoom.state } });
      }
      return;
    }

    if (type === 'move_request' && boundRoom.state) {
      const seat = seatFor(boundRoom.state, boundRoom.state.currentTurn);
      const allowed = seat.kind === 'ai' ? boundPeerId === boundRoom.hostId : seat.peerId === boundPeerId;
      if (allowed && applyMove(boundRoom.state, Number(payload.tokenId))) {
        broadcast(boundRoom, { type: 'state', roomCode: boundRoom.code, payload: { state: boundRoom.state } });
      }
      return;
    }

    if (type === 'chat') {
      const text = String(payload.text || '').trim().slice(0, 240);
      if (!text) return;
      broadcast(boundRoom, {
        type: 'chat',
        roomCode: boundRoom.code,
        senderId: boundPeerId,
        payload: {
          id: payload.id || `m_${Date.now()}`,
          senderId: boundPeerId,
          senderName: boundRoom.peerNames.get(boundPeerId) || 'Friend',
          senderColor: boundRoom.peerColors.get(boundPeerId) || null,
          text,
          isEmote: Boolean(payload.isEmote),
          isSystem: false,
          timestamp: new Date().toISOString(),
        },
      });
      return;
    }

    if (type === 'voice') {
      if (!payload.data) return;
      broadcast(
        boundRoom,
        {
          type: 'voice',
          roomCode: boundRoom.code,
          senderId: boundPeerId,
          payload: { data: payload.data, level: Number(payload.level || 0) },
        },
        boundPeerId
      );
    }
  });

  ws.on('close', () => {
    if (!boundRoom || !boundPeerId) return;
    boundRoom.clients.delete(boundPeerId);
    const seat = boundRoom.lobby.seats.find((s) => s.peerId === boundPeerId);
    if (seat) {
      if (!boundRoom.lobby.started) {
        seat.kind = 'empty';
        seat.name = `${seat.color[0].toUpperCase()}${seat.color.slice(1)} Slot`;
        seat.peerId = null;
        seat.isReady = false;
      } else {
        seat.isConnected = false;
      }
      broadcast(boundRoom, { type: 'lobby', roomCode: boundRoom.code, payload: { lobby: boundRoom.lobby } });
    }
    if (boundRoom.clients.size === 0) {
      rooms.delete(boundRoom.code);
    }
  });
});

// Cleanup idle rooms every 10 minutes
setInterval(() => {
  const cutoff = Date.now() - 2 * 60 * 60 * 1000;
  for (const [code, room] of rooms.entries()) {
    if (room.updatedAt < cutoff && room.clients.size === 0) {
      rooms.delete(code);
    }
  }
}, 10 * 60 * 1000);

server.listen(PORT, () => {
  console.log(`Friends Ludo Relay listening on :${PORT}`);
});
