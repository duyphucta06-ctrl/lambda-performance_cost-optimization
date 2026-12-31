# Security & Cost Control Checklist — Tuần 3

- **Tài khoản AWS:** `986113798155` | **Region:** `us-east-1`
- **Môi trường:** AWS Academy Learner Lab (`voclabs` / `LabRole`)
- **Thời điểm audit:** `2026-12-24 09:16:40 UTC`
- **Log gốc:** [`evidence/week3/security-audit.txt`](../evidence/week3/security-audit.txt)

## 1. Bảng kiểm tra bảo mật & quản trị tài nguyên

| # | Hạng mục | Kết quả | Bằng chứng / Ghi chú |
| :---: | :--- | :---: | :--- |
| 1 | Không hard-code AWS keys / secrets trong Git repo | ✅ PASS | Regex scan không phát hiện `AKIA*`, `ASIA*`, `aws_secret_access_key`, `aws_session_token`, private key, `ghp_*`. |
| 2 | `.gitignore` chặn file nhạy cảm | ✅ PASS (đã bổ sung) | Đã có `.env`, `.venv`; bổ sung thêm `*.pem`, `*.key` và ngoại lệ `!evidence/**/*.log` để lưu log CloudFormation. |
| 3 | Không tự tạo IAM Role mới (tương thích Learner Lab) | ✅ PASS | 6/6 hàm Lambda dự án, Step Functions và CloudFormation stack `lambda-tuning-week3-thuan` đều dùng `arn:aws:iam::986113798155:role/LabRole`; `validate-template` không yêu cầu `CAPABILITY_IAM`. |
| 4 | Gắn tag chuẩn (`Project`, `Owner`) | ✅ PASS | Toàn bộ 6/6 hàm Lambda dự án và `LambdaPowerTuning-Serverless` đều có `Project=Lambda-Optimization` và `Owner=PhamNhuThuan`. |
| 5 | Giới hạn Concurrency & tránh chi phí nền | ✅ PASS (lưu ý) | `stepfunctions/power_tuning_asl.json` đặt `MaxConcurrency: 1` (≤ 10); Provisioned Concurrency = `0` (`[]`) trên 6/6 hàm. Chưa đặt Reserved Concurrency riêng (account limit `400`, `UnreservedConcurrentExecutions: 400`). |
| 6 | S3 Block Public Access (Account & Bucket) | ✅ PASS | **Cập nhật Tuần 4 (2026-12-31):** Đã bật đủ 4 cờ (`BlockPublicAcls`, `IgnorePublicAcls`, `BlockPublicPolicy`, `RestrictPublicBuckets` = `true`) cho bucket `lambda-opt-duyphuc-2026` qua Console (`Block all public access: On`) và xác nhận bằng CLI `get-public-access-block`. Minh chứng: [`evidence/week4/s3-bpa-enabled.png`](../evidence/week4/s3-bpa-enabled.png), [`evidence/week4/s3-bpa-enabled.json`](../evidence/week4/s3-bpa-enabled.json), script [`scripts/fix_s3_block_public_access.sh`](../scripts/fix_s3_block_public_access.sh). *(Lưu ý: đã xử lý ở cấp bucket; cấp account chưa kiểm tra/bật lại trong đợt cập nhật này.)* |
| 7 | Tách bạch tài nguyên hệ thống AWS Academy | ℹ️ N/A | `FunctionCount: 11` gồm 6 hàm dự án + 5 hàm hệ thống (`RoleCreationFunction`, `RedshiftOverwatch`, `ModLabRole`, `RedshiftEventSubscription`, `MainMonitoringFunction`) bị explicit deny bởi `policy/Pvoclabs1`. |

## 2. Danh sách hàm Lambda dự án đã kiểm toán (6/6)

| Function Name | Runtime | Memory (MB) | Timeout (s) | Role | Provisioned | Tags (`Project`/`Owner`) |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| `lambda-opt-java-nosnap` | `java21` | 512 | 30 | `LabRole` | 0 | ✅ Đầy đủ |
| `lambda-opt-java-snapstart` | `java21` | 512 | 30 | `LabRole` | 0 | ✅ Đầy đủ |
| `lambda-smoke-test-thuan` | `python3.12` | 256 | 15 | `LabRole` | 0 | ✅ Đầy đủ |
| `power-tuning-executor` | `python3.12` | 256 | 120 | `LabRole` | 0 | ✅ Đầy đủ |
| `power-tuning-optimizer` | `python3.12` | 256 | 60 | `LabRole` | 0 | ✅ Đầy đủ |
| `lambda-iac-tuning-thuan` | `python3.12` | 512 | 30 | `LabRole` | 0 | ✅ Đầy đủ (+ CFN tags) |

## 3. Giám sát & Kiểm soát chi phí

- **CloudWatch Dashboard:** `Lambda-Optimization-Dashboard` (widget Invocations, Duration Avg/p95, Errors/Throttles, ConcurrentExecutions).
- **CloudWatch Alarms (trạng thái `OK`):** `Lambda-Java21-Errors-GE-1` (`Errors >= 1`) và `Lambda-Java21-Duration-P95-GT-2000ms` (`p95 > 2000 ms`), cộng thêm 2 alarm tương ứng từ CloudFormation stack `lambda-tuning-week3-thuan`.
- **Log Retention:** Log Group `/aws/lambda/lambda-iac-tuning-thuan` cấu hình `RetentionInDays: 7` và `DeletionPolicy: Delete` để tránh tích tụ chi phí lưu trữ.
- **Billing Tuần 3:** Xem minh chứng [`evidence/week3/billing-week3.png`](../evidence/week3/billing-week3.png) (AWS Billing hoặc thanh số dư Credits Learner Lab nếu bị giới hạn quyền `voclabs`).

## 4. Khuyến nghị tiếp theo (Tuần 4 / Production)

1. ~~Xác nhận với chủ bucket `lambda-opt-duyphuc-2026` để bật đủ 4 cờ S3 Block Public Access~~ — **Đã hoàn tất ở cấp bucket (Tuần 4, 2026-12-31)**; cân nhắc kiểm tra/bật thêm S3 Block Public Access ở **cấp account** nếu chính sách Learner Lab cho phép.
2. Cân nhắc đặt `ReservedConcurrentExecutions: 10` cho các hàm benchmark nhằm khóa chặt trần mở rộng ở cấp hàm.
3. Trong môi trường thật (ngoài Learner Lab), tách IAM Role theo nguyên tắc **least privilege** riêng cho Executor, Optimizer, Step Functions và CloudFormation thay vì dùng chung `LabRole`.
