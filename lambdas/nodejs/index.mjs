import crypto from "crypto";

export const handler = async (event) => {
  const iterations = Number(event?.iterations ?? 200000);
  let data = Buffer.from("lambda-optimization-benchmark");
  for (let i = 0; i < iterations; i++) {
    data = crypto.createHash("sha256").update(data).digest();
  }
  return { statusCode: 200, body: { iterations, hash: data.toString("hex").slice(0, 16) } };
};