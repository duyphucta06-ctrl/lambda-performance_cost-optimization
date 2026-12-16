// Reviewed and verified by Pham Nhu Thuan: Java 21 SHA-256 + static init block
import com.amazonaws.services.lambda.runtime.Context;
import com.amazonaws.services.lambda.runtime.RequestHandler;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.Map;

public class Handler implements RequestHandler<Map<String, Object>, Map<String, Object>> {

    private static boolean IS_COLD_START = true;
    private static final int MAX_ITERATIONS = 2_000_000;
    private static final String STATIC_WARMUP_PREFIX;
    private static final double STATIC_INIT_MS;

    static {
        long start = System.nanoTime();
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] seed = "lambda-optimization-benchmark-init".getBytes(StandardCharsets.UTF_8);
            for (int i = 0; i < 10_000; i++) {
                seed = md.digest(seed);
            }
            STATIC_WARMUP_PREFIX = HexFormat.of().formatHex(seed).substring(0, 16);
            STATIC_INIT_MS = Math.round(((System.nanoTime() - start) / 1_000_000.0) * 1000.0) / 1000.0;
        } catch (NoSuchAlgorithmException e) {
            throw new ExceptionInInitializerError(e);
        }
    }

    @Override
    public Map<String, Object> handleRequest(Map<String, Object> event, Context context) {
        boolean coldStart = IS_COLD_START;
        IS_COLD_START = false;

        int rawIter = 200_000;
        if (event != null && event.get("iterations") != null) {
            rawIter = Integer.parseInt(event.get("iterations").toString());
        }
        int iterations = Math.max(1, Math.min(rawIter, MAX_ITERATIONS));

        long start = System.nanoTime();
        String hashPrefix = computeSha256Prefix(iterations);
        double computeMs = Math.round(((System.nanoTime() - start) / 1_000_000.0) * 1000.0) / 1000.0;

        String fnName = context != null ? context.getFunctionName() : "local";
        String fnVersion = context != null ? context.getFunctionVersion() : "$LATEST";
        int memoryMb = context != null ? context.getMemoryLimitInMB() : 0;
        String requestId = context != null ? context.getAwsRequestId() : "local";
        String region = System.getenv("AWS_REGION") != null ? System.getenv("AWS_REGION") : "us-east-1";

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("runtime", "java-" + System.getProperty("java.version"));
        result.put("arch", System.getProperty("os.arch"));
        result.put("function_name", fnName);
        result.put("function_version", fnVersion);
        result.put("memory_mb", memoryMb);
        result.put("request_id", requestId);
        result.put("cold_start", coldStart);
        result.put("static_init_ms", STATIC_INIT_MS);
        result.put("static_warmup_prefix", STATIC_WARMUP_PREFIX);
        result.put("iterations", iterations);
        result.put("compute_ms", computeMs);
        result.put("hash_prefix", hashPrefix);
        result.put("region", region);

        System.out.println(toJson(result));

        Map<String, Object> response = new LinkedHashMap<>();
        response.put("statusCode", 200);
        response.put("body", result);
        return response;
    }

    private String computeSha256Prefix(int iterations) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] data = "lambda-optimization-benchmark".getBytes(StandardCharsets.UTF_8);
            for (int i = 0; i < iterations; i++) {
                data = md.digest(data);
            }
            return HexFormat.of().formatHex(data).substring(0, 16);
        } catch (NoSuchAlgorithmException e) {
            throw new RuntimeException(e);
        }
    }

    private String toJson(Map<String, Object> map) {
        StringBuilder sb = new StringBuilder("{");
        boolean first = true;
        for (Map.Entry<String, Object> entry : map.entrySet()) {
            if (!first) sb.append(",");
            first = false;
            sb.append("\"").append(entry.getKey()).append("\":");
            Object val = entry.getValue();
            if (val instanceof String) {
                sb.append("\"").append(val).append("\"");
            } else {
                sb.append(val);
            }
        }
        sb.append("}");
        return sb.toString();
    }
}
