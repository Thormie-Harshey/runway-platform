// Starts the __SERVICE__ service: loads tracing, checks settings,
// then serves the routes from app.js.
require('./tracing'); // must load first, so OpenTelemetry can wrap the libraries
const logger = require('pino')();
const { createApp } = require('./app');

// Fail fast if any configuration is missing
const required = ['PORT'];
const missing = required.filter((name) => !process.env[name]);
if (missing.length) {
  logger.error({ missing }, 'Missing environment variables');
  process.exit(1);
}

const app = createApp();

const server = app.listen(process.env.PORT, () => {
  logger.info({ port: process.env.PORT }, '__SERVICE__ listening');
});

// Graceful shutdown: stop new requests, finish current ones
const shutdown = (signal) => {
  logger.info({ signal }, 'Shutting down');
  setTimeout(() => process.exit(1), 8000).unref();
  server.close(() => process.exit(0));
};
process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);
