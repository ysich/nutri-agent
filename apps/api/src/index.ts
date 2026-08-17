import { createHttpServer } from "./http-server.js";

const port = Number(process.env.PORT ?? 8787);
const server = createHttpServer();

server.listen(port, "0.0.0.0", () => {
  console.log(`Nutri Agent API listening on http://localhost:${port}`);
});

function shutdown(signal: string) {
  console.log(`Received ${signal}; shutting down.`);
  server.close((error) => {
    if (error) {
      console.error(error);
      process.exitCode = 1;
    }
  });
}

process.on("SIGINT", () => shutdown("SIGINT"));
process.on("SIGTERM", () => shutdown("SIGTERM"));

