import { createHttpServer } from "./http-server.js";
import { LocalAccountBackend } from "./auth.js";
import { AgentService } from "./service.js";

const port = Number(process.env.PORT ?? 8787);
const host = process.env.HOST?.trim() || "127.0.0.1";
const accounts = new LocalAccountBackend();
const server = createHttpServer(new AgentService(), accounts);

server.listen(port, host, () => {
  console.log(`Nutri Agent API listening on http://${host}:${port}`);
});

function shutdown(signal: string) {
  console.log(`Received ${signal}; shutting down.`);
  server.close((error) => {
    accounts.close();
    if (error) {
      console.error(error);
      process.exitCode = 1;
    }
  });
}

process.on("SIGINT", () => shutdown("SIGINT"));
process.on("SIGTERM", () => shutdown("SIGTERM"));
