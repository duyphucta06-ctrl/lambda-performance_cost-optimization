# BÁO CÁO TỔNG KẾT CUỐI KHÓA — ĐIỆN TOÁN ĐÁM MÂY (4 TUẦN)
## Đề tài: AWS Lambda Performance and Cost Optimization: Memory Tuning, Cold Starts, SnapStart (Group: Serverless)

---

## 1. Thông tin chung & Minh chứng Dự án
- **Môn học:** Điện toán đám mây — Giai đoạn 2, HK1 2026–2027 (HCMUTE)
- **Giảng viên hướng dẫn (GVHD):** Huỳnh Xuân Phụng
- **Nhóm thực hiện:**
  - **Thành viên 1:** Tạ Nguyễn Duy Phúc (MSSV: `24139038`) — AWS Account: `3814-9192-9808` — Owner Tag: `DuyPhuc`
  - **Thành viên 2:** Phạm Như Thuần (MSSV: `24139054`) — AWS Account: `9861-1379-8155` — Owner Tag: `PhamNhuThuan`
- **GitHub Repository:** https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization
- **Video Demo (≤ 10 phút):** https://youtu.be/PciAmRckvqs
- **Môi trường và Ràng buộc:** AWS Academy Learner Lab | Region `us-east-1` | IAM `LabRole` (không tự tạo IAM User/Role mới) | Concurrency ≤ 10 (`MaxConcurrency = 1`) | Tags chuẩn `Project=Lambda-Optimization`, `Owner=DuyPhuc / PhamNhuThuan`.

---

## 2. Kiến trúc Hệ thống Tổng thể
Hệ thống đánh giá đồng nhất 1 tác vụ CPU-bound (**băm SHA-256 `200,000` vòng**) trên **3 runtime (Python 3.12, Node.js 20.x, Java 21 Corretto)** gồm 4 tầng:
1. **Điều phối & Benchmark:** AWS CloudShell (`benchmarks/run_benchmark.py`) và **AWS Step Functions (`LambdaPowerTuning-Serverless`)** chạy bằng `LabRole`, `MaxConcurrency = 1 ≤ 10` gồm `Map (ExecuteAtMemory)` và `Task (OptimizeAndRestore)`.
2. **Serverless Compute (3 nhóm thực nghiệm):**
   - **Nhóm A (Memory Tuning):** `lambda-opt-py-x86`, `lambda-opt-py-arm64`, `lambda-opt-node-x86` (`128–2048 MB`).
   - **Nhóm B (Cold Starts):** `lambda-opt-py-x86` (Non-VPC tối giản) vs `lambda-opt-py-heavy` (gói 10 MB) vs `lambda-opt-py-vpc` (gắn VPC Multi-AZ `10.0.0.0/16`, 2 Public Subnets `us-east-1a`/`1b`, IGW, không NAT Gateway).
   - **Nhóm C (SnapStart và Provisioned Concurrency):** `lambda-opt-java-nosnap` vs `lambda-opt-java-snapstart` (`ApplyOn=PublishedVersions`, Versions `v2→v7`, Alias `prod` trỏ `v7` sau khi xử lý lỗi `SnapStartRegenerationFailureException`) + xác minh ràng buộc SCP `p-wqwm01k5`.
3. **Lưu trữ & Hạ tầng IaC:** Amazon S3 (`lambda-opt-duyphuc-2026`, `/artifacts`, `/results`) và CloudFormation stack `lambda-tuning-week3-thuan` (`iac/serverless-tuning-stack.yaml`, 7 tham số, 4 tài nguyên, không yêu cầu `CAPABILITY_IAM`).
4. **Giám sát & Cảnh báo:** Amazon CloudWatch Logs (`REPORT`), `Lambda-Optimization-Dashboard` (4 widget) và 2 CloudWatch Alarms (`Duration p95 > 2000 ms`, `Errors >= 1`).

![Sơ đồ Kiến trúc Hệ thống](architecture.png)

---

## 3. Tổng hợp Kết quả Thực nghiệm và Phân tích Định lượng

### 3.1. Nhóm A và Step Functions Power Tuning — So sánh 3 Runtime (Python, Node.js, Java 21)
*(Nguồn: `benchmarks/results/sfn_py_x86.json`, `sfn_py_arm64.json`, `sfn_node_x86.json`, `sfn_java21.json` — đơn giá `us-east-1`: `x86_64 = $0.0000166667/GB-s`, `arm64 = $0.0000133334/GB-s`, Request `= $0.20/1M`)*

| Runtime / Kiến trúc | Cost-Optimized (Rẻ nhất) | Balanced (Cân bằng nhất) | Speed-Optimized (Nhanh nhất) | Warm tại `512 MB` |
| :--- | :---: | :---: | :---: | :---: |
| **Python 3.12 (`arm64`)** | **`512 MB`** (`396.56 ms` \| **`$2.85/1M`**) | **`512 MB`** (`396.56 ms` \| **`$2.85/1M`**) | **`2,048 MB`** (**`111.81 ms`** \| `$3.19/1M`) | **396.56 ms \| $2.85** |
| **Python 3.12 (`x86_64`)** | `512 MB` (`481.62 ms` \| `$4.22/1M`) | `1,024 MB` (`244.07 ms` \| `$4.28/1M`) | `2,048 MB` (`139.60 ms` \| `$4.87/1M`) | 481.62 ms \| $4.22 |
| **Java 21 (`x86_64`)** | `256 MB` (`1,249.29 ms` \| `$5.41/1M`) | **`1,769 MB`** (`186.64 ms` \| `$5.58/1M`) | `2,048 MB` (`179.30 ms` \| `$6.19/1M`) | 641.99 ms \| $5.55 |
| **Node.js 20.x (`x86_64`)** | **`1,024 MB`** (`1,067.48 ms` \| `$18.00/1M`) | **`1,024 MB`** (`1,067.48 ms` \| `$18.00/1M`) | `1,769 MB` (`639.11 ms` \| `$18.62/1M`) | 2,283.00 ms \| $19.23 |

- **Phát hiện chính:**
  - `Python 3.12 (arm64)` tại `512 MB` **rẻ hơn 32.4%** (`$2.85` vs `$4.22/1M`) và **nhanh hơn 17.7%** so với `x86_64`; tại `2,048 MB` đạt tốc độ nhanh nhất toàn hệ thống (`111.81 ms`).
  - `Java 21` tăng từ `512 MB → 1,769 MB` **nhanh hơn 3.44×** (`641.99 → 186.64 ms`) và **6.69×** so với `256 MB` trong khi chi phí chỉ tăng `+0.57%` (`$5.55 → $5.58/1M`).
  - `Node.js 20.x` tăng từ `128 MB` (`9,688.64 ms`, `$20.39/1M`) lên `1,024 MB` **nhanh hơn 9.1× và rẻ hơn 11.7%** (`$18.00/1M`); lên `1,769 MB` **nhanh hơn 15.2× và rẻ hơn 8.7%**.

![Biểu đồ 1: Memory Tuning Latency vs Cost](charts/chart1_memory_tuning_latency_vs_cost.png)
![Biểu đồ 2: So sánh 3 Runtime tại 512MB](charts/chart2_runtime_comparison_512mb.png)

### 3.2. Nhóm B (Cold Starts) và Nhóm C (Java 21 SnapStart & Provisioned Concurrency)
- **Nhóm B (Python 3.12, `512 MB`, `n = 3`):** `Non-VPC Minimal` (`Init TB = 103.8 ms`, `E2E = 605.0 ms`), `Heavy 10MB` (`Init TB = 84.9 ms`, `E2E = 558.8 ms`), `VPC-Attached` (`Init TB = 79.3 ms`, `E2E = 551.9 ms`). Nhờ cơ chế **Hyperplane ENI**, Cold Start trong VPC không chậm hơn Non-VPC; đánh đổi thực tế nằm ở thời gian tạo ENI lúc deploy (~30s), hàm chuyển `Inactive` sau ~2 tuần rảnh (`ResourceNotReadyException` khôi phục trong ~20s) và thời gian thu hồi ENI khi xóa hàm (15–40 phút).
- **Nhóm C (Java 21, `512 MB`, `n = 5` Cold Starts):**
  - **Billing:** Bật SnapStart loại bỏ `Init Duration` (`506.82 → 0.00 ms`), **giảm 19.88% `Billed Duration`** (`1,307.80 → 1,047.80 ms`, tiết kiệm `$2.17 / 1M Cold Starts`).
  - **End-to-End Cold Start Latency:** Cộng đủ mọi thành phần thời gian, bản SnapStart (`Restore 753.44 + Duration 845.62 = 1,599.06 ms`) **chậm hơn `+22.3%` (`+291.80 ms`)** so với No-SnapStart (`Init 506.82 + Duration 800.44 = 1,307.26 ms`) vì hàm Java thuần có `Init` nhẹ hơn `Restore`. SnapStart chỉ giảm độ trễ End-to-End rõ rệt với ứng dụng khởi tạo nặng (`Init > 1,000–5,000 ms` như Spring Boot/Hibernate/AWS SDK lớn).
  - **Provisioned Concurrency:** Bị chặn bởi **SCP `p-wqwm01k5`** (`AccessDeniedException` khi gọi `lambda:PutProvisionedConcurrencyConfig`) trên Learner Lab — xác nhận `ProvisionedConcurrencyConfigs: []` (`= 0`) trên toàn bộ hàm.

![Biểu đồ 3: Cold Start và Java 21 SnapStart](charts/chart3_coldstart_and_snapstart.png)

---

## 4. Giám sát CloudWatch, Bảo mật, Chuẩn hóa Múi giờ và IaC
- **Làm rõ cửa sổ quan sát CloudWatch (`Lambda-Optimization-Dashboard`, khung 1 giờ UTC ngày `24/12/2026`):**
  - Trong đợt chạy Step Functions lúc **`08:34 UTC`**, hàm `lambda-opt-java-nosnap` đạt `20 Invocations`, `Duration Avg = 549.14 ms`, `p95 = 1,270 ms` (`1.27K ms`), `Errors = 0`, `ConcurrentExecutions Max = 1`.
  - Trong đợt tạo lưu lượng kiểm thử kế tiếp lúc **`08:46–08:48 UTC`**, đường `Duration` của `lambda-opt-java-snapstart` giảm về vùng **`600–850 ms`**; cả 2 Alarm (`Lambda-Java21-Duration-P95-GT-2000ms` đo **`615.8 ms < 2,000 ms`** và `Lambda-Java21-Errors-GE-1` đo **`0 < 1`**) đều chuyển sang trạng thái **`OK` (xanh lá)**.
- **Làm rõ quy ước chuẩn hóa múi giờ nhật ký Git:** Ở Tuần 2, 3 commit Nhóm C của Phạm Như Thuần thực hiện rạng sáng `17/12/2026 (UTC+7)` tương ứng `16/12/2026 17:xx (UTC)` trên `git log`; nhóm đã hiệu chỉnh trong `docs/BaoCaoTuan2_Revised.md` (`da735f5`) và thống nhất ghi toàn bộ mốc ngày nhật ký theo ngày **`UTC`** khớp `git log` (kèm chú thích `UTC+7` nếu qua nửa đêm).
- **Bảo mật và Khắc phục `WARN` S3 ở Tuần 4:** Quét regex `0` secrets trong repo; 100% tài nguyên dự án dùng `LabRole`, đủ tag `Project`/`Owner`, `MaxConcurrency = 1 ≤ 10`, `ProvisionedConcurrency = 0`. Cảnh báo `WARN` Tuần 3 trên `lambda-opt-duyphuc-2026` đã được khắc phục dứt điểm bằng `scripts/fix_s3_block_public_access.sh` bật đủ **4/4 cờ `true`** (`BlockPublicAcls`, `IgnorePublicAcls`, `BlockPublicPolicy`, `RestrictPublicBuckets`), cập nhật `docs/security-checklist.md` mục #6 sang **`PASS`**.
- **Tự động hóa IaC:** Template `iac/serverless-tuning-stack.yaml` (7 tham số, 4 tài nguyên) vượt qua `validate-template` không cần `CAPABILITY_IAM`, đã deploy thành công stack `lambda-tuning-week3-thuan` (`CREATE_COMPLETE`) kèm `RetentionInDays: 7` và `DeletionPolicy: Delete`.

---

## 5. Kiểm thử Tích hợp, Tổng kết Chi phí và Dọn dẹp Tài nguyên
- **Kiểm thử tích hợp cuối khóa (TRƯỚC khi dọn dẹp):**
  - **Account Phúc (`3814-9192-9808`, `31/12/2026 09:15 UTC`, `evidence/week4/integration-test-phuc.log`):** **PASS 4/4 bước**:
    1. VPC `vpc-00026c67a48a9d582` (`2 Subnets`).
    2. `7/7` hàm Lambda dự án dùng `LabRole`, `PC = 0`, đủ tag `Project=Lambda-Optimization`, `Owner=DuyPhuc`.
    3. Smoke invoke (`50,000` vòng SHA-256) 3 hàm `lambda-opt-py-arm64` (`117.21 ms`), `lambda-opt-node-x86` (`698.53 ms`), `lambda-opt-py-vpc` (`128.25 ms`) đều trả `statusCode: 200` và trùng khớp tuyệt đối **`hash_prefix: 444be7e19572e29d`**.
    4. Step Functions Smoke Run (`512 MB`, `1,024 MB`, `MaxConcurrency = 1`): **`SUCCEEDED (09:16:13 UTC)`** (`512 MB`: `124.12 ms`, `$1.0333/1M`; `1,024 MB`: `69.03 ms`, `$1.1333/1M`; tự khôi phục `512 MB`).
  - **Account Thuần (`9861-1379-8155`, `evidence/week4/integration-test-thuan.log`, `01a`–`01e`):** **PASS 15/15 bài test (`PASS=15 | FAIL=0`)** — xác thực S3 Block Public Access `4/4 true` (`s3-bpa-enabled.json`, `s3-bpa-enabled.png`), Java 21 SnapStart alias `prod` trỏ `v7`, CloudWatch Dashboard & 4 Alarms `OK`, và CloudFormation stack `lambda-tuning-week3-thuan` (`CREATE_COMPLETE`).
- **Dọn dẹp toàn bộ tài nguyên (SAU khi hoàn tất kiểm thử):**
  - **Account Phúc (`31/12/2026 11:00 UTC`, `evidence/week4/cleanup-phuc.log`):** Sau khi AWS giải phóng Hyperplane ENI (`ENIs = 0`), đã xóa sạch `LambdaPowerTuning-Serverless`, `7/7` hàm Lambda dự án + Log Groups, Public RT, IGW, 2 Subnets (`subnet-06c30269b2f2e04c4`, `subnet-0c817ce24b7988301`) và VPC `vpc-00026c67a48a9d582` (`Remaining StepFunctions:` trống, `Remaining Project VPC:` trống; giữ nguyên 5 hàm hệ thống AWS Academy).
  - **Account Thuần (`9861-1379-8155`, `01/01/2027 06:06 UTC`, `evidence/week4/cleanup-thuan.log`):** Đã thực thi `scripts/cleanup_thuan.sh` xóa sạch CloudFormation stack `lambda-tuning-week3-thuan`, CloudWatch Dashboard và Alarms, State Machine `LambdaPowerTuning-Serverless`, 5 hàm Lambda độc lập + Log Groups, và S3 bucket `lambda-opt-duyphuc-2026` (`Remaining Dashboards`, `Alarms`, `StepFunctions`, `S3 Buckets` đều trống; chỉ giữ nguyên stack và 5 hàm hệ thống AWS Academy).
- **Tổng chi phí toàn khóa (4 tuần):**
  - Account `3814-9192-9808` (Phúc): **`$0.00 / $50.00`** (`evidence/week4/03-billing-final-phuc.png`).
  - Account `9861-1379-8155` (Thuần): **`$0.00 / $50.00`** (`evidence/week4/03-billing-final-thuan.png`).

---

## 6. Đề xuất Cấu hình Production & Hướng phát triển (Giai đoạn 2–3)
1. **Khuyến nghị cấu hình Production:**
   - Ưu tiên **`arm64` (Graviton2)** cho Python/Node.js/Java (giảm ~20–32% chi phí compute).
   - Chạy **Step Functions Lambda Power Tuning** định kỳ cho workload CPU-bound (tránh mặc định `128 MB`; điểm tối ưu thường nằm ở `512–1,769 MB`).
   - Chỉ bật **Java SnapStart** khi `Init Duration > Restore Duration (~750 ms)` và xóa phiên bản cũ để tránh phí lưu trữ snapshot.
   - Cấu hình `ReservedConcurrentExecutions`, Log Retention (`7–30 ngày`) và CloudWatch Alarms (`Duration p95`, `Errors`) ngay từ đầu.
2. **Định hướng phát triển (Giai đoạn 2–3 theo đề tài):**
   - **Giai đoạn 2:** Pipeline tự động phân tích CloudWatch Logs Insights (`REPORT`) để đề xuất cấu hình bộ nhớ tối ưu theo dữ liệu vận hành thực.
   - **Giai đoạn 3:** Tích hợp kiểm thử Power Tuning & ngưỡng p95 vào **CI/CD (GitHub Actions)** để phát hiện sớm suy giảm hiệu năng (Performance Regression).
   - **Nghiên cứu:** Xây dựng mô hình dự đoán hiện tượng & độ trễ **Cold Start** theo runtime, package size, lịch trình tải và cấu hình mạng.
