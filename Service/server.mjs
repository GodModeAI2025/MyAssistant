import { createServer as httpServer } from 'node:http';
import { createServer as httpsServer } from 'node:https';
import { configuration, handler } from './relay.mjs';

function startupFailed() {
  console.error('Lumi konnte nicht starten. Bitte Variablen, Zertifikate, Zählerdatei und Port prüfen.');
  process.exitCode = 1;
}

try {
  const config = configuration(process.env);
  const options = {
    maxHeaderSize: 8192, headersTimeout: 5000, requestTimeout: 10_000,
    connectionsCheckingInterval: 1000, keepAliveTimeout: 5000
  };
  const handle = handler(config, fetch);
  const server = config.tls
    ? httpsServer({ ...options, ...config.tls }, handle)
    : httpServer(options, handle);
  server.maxConnections = 32;
  server.on('error', startupFailed);
  server.listen(config.port, config.host);
} catch {
  startupFailed();
}
