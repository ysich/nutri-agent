import { Agent, type AgentTool } from "@earendil-works/pi-agent-core";
import { builtinModels } from "@earendil-works/pi-ai/providers/all";

export interface AgentImage {
  type: "image";
  data: string;
  mimeType: "image/jpeg" | "image/png" | "image/webp";
}

export interface AgentRunResult {
  text: string;
  model: string;
}

let models: ReturnType<typeof builtinModels> | undefined;

export function isAgentEnabled(): boolean {
  return process.env.AGENT_DISABLED?.toLocaleLowerCase() !== "true";
}

export async function runAgent(options: {
  systemPrompt: string;
  prompt: string;
  tools: AgentTool<any>[];
  images?: AgentImage[];
}): Promise<AgentRunResult> {
  const provider = process.env.AI_PROVIDER?.trim() || "openai";
  const modelId = process.env.AI_MODEL?.trim() || "gpt-4o-mini";
  models ??= builtinModels();
  const model = models.getModel(provider, modelId);
  if (!model) throw new Error(`Unknown model: ${provider}/${modelId}`);

  const agent = new Agent({
    initialState: {
      systemPrompt: options.systemPrompt,
      model,
      tools: options.tools,
      messages: [],
      thinkingLevel: "low",
    },
    streamFn: models.streamSimple.bind(models),
    toolExecution: "sequential",
    beforeToolCall: async ({ toolCall }) => {
      if (!options.tools.some((tool) => tool.name === toolCall.name)) {
        return { block: true, reason: "Tool is not in this request's allowlist", terminate: true };
      }
    },
  });

  let text = "";
  const unsubscribe = agent.subscribe((event) => {
    if (event.type === "message_update" && event.assistantMessageEvent.type === "text_delta") {
      text += event.assistantMessageEvent.delta;
    }
  });
  try {
    if (options.images?.length) await agent.prompt(options.prompt, options.images);
    else await agent.prompt(options.prompt);
    await agent.waitForIdle();
    return { text: text.trim(), model: `${provider}/${modelId}` };
  } finally {
    unsubscribe();
    agent.abort();
  }
}

