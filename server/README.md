# Friends Ludo — Online Relay Server

Zero-database WebSocket server that powers **Online Play** (room codes, authoritative dice rolls & turn validation, chat/emotes, and live IMA-ADPCM voice relay) for the Friends Ludo Flutter app.

## Run Locally

```bash
cd server
npm install
npm start
```

Server listens on `ws://localhost:8080` with health check at `http://localhost:8080/health`.

## Free One-Click Deploy (Render)

1. Push this repo to GitHub.
2. Create a new **Blueprint** or **Web Service** on [Render](https://render.com) pointing to `server/` (uses `server/render.yaml`).
3. Copy the resulting `wss://<your-service>.onrender.com` URL and paste it in **Play Online → Relay Server URL** inside the app!

## Docker

```bash
docker build -t friends-ludo-relay ./server
docker run -p 8080:8080 friends-ludo-relay
```
