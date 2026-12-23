// Savannah's socket for the Apache-2.0 Ardia command engine: DevTools for
// `browse` (SavannahSocket), and the control protocol for tabs, groups,
// commands and events (outgoing, incoming). The endpoint string names a
// client, a world and a space. No TCP port is opened, no other browser dialled.
import { createHash, randomUUID } from "node:crypto";
import { lstatSync, readFileSync, renameSync, unlinkSync, writeFileSync } from "node:fs";
import { createConnection, Socket } from "node:net";
import { homedir } from "node:os";
import { join } from "node:path";

const OFF = "Open Savannah and turn on Let coding agents use Savannah in Settings › About › Developer";
type Place = { world?: string, space?: string, profile?: string, client?: string };

function place(url: string): { key: string, place: Place, folder: string } {
  const match = /^ws:\/\/savannah\.invalid\/devtools\/browser\/([A-Za-z0-9_-]+)$/.exec(url);
  if (!match) throw new Error("Savannah only accepts its own local socket");
  const key = match[1] as string;
  const place = JSON.parse(Buffer.from(key, "base64url").toString()) as Place;
  const suffix = place.world && /^[a-z0-9-]+$/.test(place.world) ? " (" + place.world + ")" : "";
  return { key, place, folder: join(homedir(), "Library/Application Support/Search" + suffix) };
}

const here = () => place(process.env["ARDIA_WS"] ?? "");
export const controlPath = () => join(here().folder, "Agent", "agent.sock");

// The answer you gave this client, so its next connection isn't a new
// question. Savannah forgets it on Stop, on quitting or after an idle hour.
function grantFile(url: string): string {
  const { key, folder } = place(url);
  return join(folder, "AgentCLI", "grant-" + createHash("sha256").update(key).digest("hex").slice(0, 16));
}

function hello(url: string): Record<string, unknown> {
  const { place: { client, space, profile } } = place(url);
  let grant: string | undefined;
  try {
    const file = grantFile(url), info = lstatSync(file);
    if (info.isFile() && info.uid === process.getuid!() && !(info.mode & 0o077)) grant = readFileSync(file, "utf8");
  } catch {}
  return { do: "hello", developer: true, client: client || "Savannah CLI", space, profile, grant };
}

function keep(url: string, grant: unknown): void {
  if (typeof grant !== "string" || !grant) return;
  const file = grantFile(url), next = file + "." + randomUUID();
  try {
    writeFileSync(next, grant, { mode: 0o600, flag: "wx" });
    renameSync(next, file);
  } catch {
    try { unlinkSync(next); } catch {}
  }
}

/** A request of the control protocol, as the app takes it. */
export function outgoing(request: Map<string, any>, method: string): void {
  if (method !== "hello") return void request.set("do", "control");
  for (const [key, value] of Object.entries(hello(process.env["ARDIA_WS"] ?? ""))) if (value !== undefined) request.set(key, value);
}

/** The app's answer to hello, as the control protocol has it. */
export function incoming(message: any): any {
  if (!(message instanceof Map) || message.has("id")) return message;
  if (message.get("allowed") === true) {
    keep(process.env["ARDIA_WS"] ?? "", message.get("grant"));
    return new Map<string, any>([["id", 1n], ["result", new Map<string, any>([["app", "Savannah"], ["protocol", 4n], ["version", "1"]])]]);
  }
  if (message.has("error")) message.set("id", null);
  return message;
}

export class SavannahSocket {
  readyState = 0;
  extensions = "";
  private stream?: Socket;
  private reason = "Savannah ended the session";
  private buffer = "";
  onopen?: () => void;
  onclose?: (event: {code: number, reason: string}) => void;
  onmessage?: (event: {data: string}) => void;

  constructor(private readonly url: string) {
    const dir = join(place(url).folder, "Agent"), path = join(dir, "agent.sock");
    queueMicrotask(() => {
      if (this.readyState !== 0) return;
      try {
        const folder = lstatSync(dir), sock = lstatSync(path);
        if (!folder.isDirectory() || !sock.isSocket() || folder.uid !== process.getuid!() ||
            sock.uid !== process.getuid!() || (folder.mode & 0o077)) throw Error("unsafe socket");
        const stream = this.stream = createConnection({path});
        stream.setEncoding("utf8");
        stream.on("connect", () => stream.write(JSON.stringify(hello(url)) + "\n"));
        stream.on("data", data => this.read(String(data)));
        stream.on("error", err => this.fail(err.message));
        stream.on("close", () => this.fail(this.reason));
      } catch {
        this.fail(OFF);
      }
    });
  }

  private read(chunk: string) {
    this.buffer += chunk;
    let end;
    while ((end = this.buffer.indexOf("\n")) !== -1) {
      const line = this.buffer.slice(0, end);
      this.buffer = this.buffer.slice(end + 1);
      if (this.readyState === 0) {
        const answer = JSON.parse(line);
        if (!answer.allowed) return this.fail(answer.error?.message ?? "Developer access refused");
        keep(this.url, answer.grant);
        this.readyState = 1;
        this.onopen?.();
      } else if (this.readyState === 1) this.onmessage?.({data: line});
    }
  }

  send(text: string) {
    const data = JSON.parse(text);
    for (const command of Array.isArray(data) ? data : [data]) {
      this.stream!.write(JSON.stringify({...command, do: "devtools"}) + "\n");
    }
  }
  close(code = 1000) { this.fail("Closed", code); }
  terminate() { this.close(); }
  private fail(reason: string, code = 1006) {
    if (this.readyState === 3) return;
    this.readyState = 3;
    this.stream?.destroy();
    this.onclose?.({code, reason});
  }
}
