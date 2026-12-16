import crypto from "crypto";
import { performance } from "perf_hooks";

let isColdStart = true;
const MAX_ITERATIONS = 2000000;
export const handler = async (event, context) => {
  const coldStart = isColdStart;
  isColdStart = false;
  const rawIter = Number(event?.iterations ?? 200000);
  const iterations = Math.max(1, Math.min(Number.isFinite(rawIter) ? Math.floor(rawIter) : 200000, MAX_ITERATIONS));
  const start = performance.now();
  let data = Buffer.from("lambda-optimization-benchmark");
  for (let i = 0; i < iterations; i++) {
    data = crypto.createHash("sha256").update(data).digest();
  }
  const computeMs = Number((performance.now() - start).toFixed(3));
  const result = {
    runtime: `nodejs-${process.version}`,
    arch: process.arch,
    function_name: context?.functionName ?? "local",
    memory_mb: Number(context?.memoryLimitInMB ?? 0),
    request_id: context?.awsRequestId ?? "local",
    cold_start: coldStart,
    iterations,
    compute_ms: computeMs,
    hash_prefix: data.toString("hex").slice(0, 16),
    region: process.env.AWS_REGION ?? "us-east-1",
  };
  console.log(JSON.stringify(result));
  return { statusCode: 200, body: result };
};