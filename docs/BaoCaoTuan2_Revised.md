# Lambda Performance and Cost Optimization: Memory Tuning, Cold Starts, SnapStart (Group: Serverless) — Tuần 2

## 1. Thông tin chung và Khắc phục góp ý Tuần 1
- GitHub Repository: https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization
- Region và IAM: `us-east-1` | `LabRole` (không tự tạo IAM User/Role)
- AWS Account ID: `3814-9192-9808` (Tạ nguyễn Duy Phúc) và `9861-1379-8155` (Phạm Như Thuần)
- Quy chuẩn Tagging: `Project = Lambda-Optimization`, `Owner = DuyPhuc` / `PhamNhuThuan`
- Khắc phục góp ý Tuần 1:
  - Do Báo cáo Tuần 1 đã chuyển trạng thái `Đã duyệt` nên hệ thống khóa chỉnh sửa trực tiếp; nhóm xin bổ sung chính thức 2 commit S3/IAM của Thành viên 2 từ Tuần 1:
    - https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/1ef3292424aaba46ad54cca46a478feb9454fe27
    - https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/49f561545936c2ef98ad5d7465059852dffb1427
  - Toàn bộ liên kết ở Tuần 2 đã chuẩn hóa sang dạng `/commit/...` và push đầy đủ lên GitHub trước khi nộp báo cáo; bổ sung đầy đủ mã nguồn và log CloudWatch cho Smoke Test và cả 3 nhóm Lambda (Python, Node.js, Java 21 SnapStart).
- Hiệu chỉnh theo nhận xét Tuần 2 của GVHD:
  1. Tính lại đầy đủ End-to-End Cold Start Latency cho Nhóm C (`Restore + Duration = 1,599.06 ms` vs `Init + Duration = 1,307.26 ms`) và viết lại kết luận độ trễ khách quan.
  2. Tính lại dòng Node.js `128 MB` bằng trung bình 3 lượt Warm (`9,508.4 ms`, `$20.010/1M`) và điền đủ 2 ô Cold (`157.3 ms`, `10,675.2 ms`) từ CSV gốc.
  3. Chuẩn hóa mốc ngày commit

## 2. Nhật ký công việc theo ngày và Phân chia vai trò
| Họ và tên | MSSV | Ngày thực hiện | Vai trò và Công việc cụ thể | Số giờ |
| :--- | :---: | :---: | :--- | :---: |
| Tạ Nguyễn Duy Phúc | 24139038 | 16-17/12/2026 | 16/12: Viết và nâng cấp Lambda Python 3.12 (`x86_64`/`arm64`) và Node.js 20.x, triển khai Nhóm A (Memory Tuning) và Nhóm B (Non-VPC vs VPC-attached, Heavy Package 10MB), viết và chạy `benchmarks/run_benchmark.py` thu thập CloudWatch `REPORT` logs/CSV và chụp bộ ảnh minh chứng (8 commits). 17/12: Đối chiếu kết quả Nhóm C và tổng hợp báo cáo Tuần 2 | 8h |
| Phạm Như Thuần | 24139054 | 16-17/12/2026 | 16/12: Hoàn thiện Smoke Test Lambda (`lambda-smoke-test-thuan`) + CloudWatch `REPORT` log (1 commit). Triển khai Nhóm C Java 21 Corretto (`lambda-opt-java-nosnap` vs `lambda-opt-java-snapstart` qua Published Versions v2→v6 & Alias `prod`), benchmark 5 lượt Cold Start/biến thể, viết `scripts/run_pc_safe.sh` kiểm chứng ràng buộc SCP đối với Provisioned Concurrency. 17/12: Lập báo cáo kỹ thuật Nhóm C (3 commits) | 8h |

## 3. Nội dung thực hiện và Minh chứng theo Git Commit
### 3.1. Triển khai Nhóm A — Memory Tuning (Python 3.12 và Node.js 20.x)
- Triển khai cùng workload CPU-bound (băm SHA-256 `200,000` vòng) trên Python 3.12 (`lambda-opt-py-x86`, `lambda-opt-py-arm64`) và Node.js 20.x (`lambda-opt-node-x86`), đo kiểm trên các mức RAM `128MB → 2048MB` (`concurrency = 1 ≤ 10`, đầy đủ dữ liệu trong `benchmarks/results/week2_benchmark_results.csv` và `benchmarks/results/week2_cloudwatch_reports.log`).
  - Commit mã nguồn Python ban đầu do AI gợi ý: https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/e72e10abb71aa2d6eb229ae7f35a3729a10fb774
  - Commit mã nguồn Python do nhóm chỉnh sửa & hoàn thiện: https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/e0895e9a9489249d939b2a9014633cce3e45d84d
  - Commit script deploy Python (`scripts/deploy_py_lambda.sh`): https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/9cc2880cd26123f549f17041b31ae640e41dadd5
  - Commit mã nguồn Node.js ban đầu do AI gợi ý: https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/92088b94aa86bc862ec334c3105480c1d8eea22d
  - Commit mã nguồn Node.js do nhóm chỉnh sửa và hoàn thiện: https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/fe15d0bc64e2f7afc0c61edb11398fa652a0d585
- Bảng 3.1a - Kết quả Node.js 20.x (`lambda-opt-node-x86`, 1 Cold + TB 3 Warm mỗi mức RAM):

| Mức RAM | Cold Init (ms) | Cold Duration (ms) | Warm Duration TB (ms) | Warm Cost / 1M req (USD) |
| :---: | :---: | :---: | :---: | :---: |
| `128 MB` | 157.3 ms | 10,675.2 ms | 9,508.4 ms | $20.010 |
| `256 MB` | 149.6 ms | 4,794.4 ms | 4,628.0 ms | $19.485 |
| `512 MB` | 159.8 ms | 2,464.9 ms | 2,254.1 ms | $18.989 |
| `1,024 MB` | 177.1 ms | 1,255.2 ms | 1,180.5 ms | $19.883 |
| `1,769 MB` (1 vCPU) | 184.0 ms | 697.2 ms | 650.1 ms (-14.1×) | $18.934 (Tối ưu nhất) |

- Bảng 3.1b - Kết quả Python 3.12 (`x86_64` vs `arm64` Graviton2, TB 3 Warm mỗi mức RAM):

| Mức RAM | `py-x86` Warm Dur TB (ms) | `py-x86` Cost / 1M (USD) | `py-arm64` Warm Dur TB (ms) | `py-arm64` Cost / 1M (USD) | Tiết kiệm `arm64` |
| :---: | :---: | :---: | :---: | :---: | :---: |
| `128 MB` | 1,798.0 ms | $3.947 | 2,017.4 ms | $3.563 | -9.7% |
| `256 MB` | 956.1 ms | $4.185 | 803.7 ms | $2.881 (rẻ nhất) | -31.2% |
| `512 MB` | 474.4 ms | $4.158 | 476.5 ms | $3.380 | -18.7% |
| `1,024 MB` | 246.5 ms | $4.317 | 250.6 ms | $3.551 | -17.7% |
| `1,769 MB` | 142.5 ms | $4.317 | 146.0 ms | $3.571 (cân bằng nhất) | -17.3% |
| `2,048 MB` | 138.7 ms | $4.844 | 147.3 ms | $4.138 | -14.6% |

- Xác thực CloudWatch Logs (`lambda-opt-py-x86`, `512 MB`): Ghi nhận trực tiếp `Max Memory Used = 38 MB` (Cold Start: `Init = 100.07 ms`, `Duration = 533.49 ms`, `Billed = 634 ms`; Warm Start kế tiếp: `Duration = 497.87 ms`, `Billed = 498 ms`, không còn `Init Duration`).
### 3.2. Triển khai Nhóm B - Cold Starts (Non-VPC vs. VPC-attached và Heavy Package 10MB) và Benchmark CloudWatch
- Triển khai `lambda-opt-py-vpc` (gắn vào VPC Multi-AZ `vpc-00026c67a48a9d582`, Subnets `subnet-06c30269b2f2e04c4` và `subnet-0c817ce24b7988301`, SG `sg-00651a7eaf4d40abd` từ Tuần 1, không NAT Gateway) và `lambda-opt-py-heavy` (gói ~10 MB) để so sánh `Init Duration` với `lambda-opt-py-x86` (Non-VPC tối giản) ở mức `512 MB`.
- Chạy `benchmarks/run_benchmark.py` (`concurrency = 1 ≤ 10`), trích xuất dòng `REPORT` thật từ CloudWatch Logs và lưu trực tiếp vào repo (`benchmarks/results/week2_benchmark_results.csv`, `benchmarks/results/week2_cloudwatch_reports.log`; ghi nhận giới hạn phân quyền `AccessDenied` khi ghi chéo tài khoản S3 giữa 2 tài khoản Learner Lab riêng).
  - Commit script deploy Node.js và Nhóm B (`scripts/deploy_node_and_coldstart.sh`): https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/55fd526b8a4dc95c04ef2881d1d33e82d12a8976
  - Commit script benchmark (`benchmarks/run_benchmark.py`): https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/daba051e4c4971a4bd0e6946dad8088174f391fd
  - Commit dữ liệu CSV, log CloudWatch `REPORT` thật và bộ ảnh minh chứng (`evidence/week2/`): https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/6853b9f1daa9a71057d072335ba9a30a8f5aa995
- Kết quả đo thực tế nổi bật (Nhóm B - Python 3.12, `512 MB`, `n = 3` lượt Cold/Warm mỗi biến thể):

| Biến thể (`512 MB`, Python 3.12) | Cold Init TB (ms) | Cold Duration TB (ms) | Warm Duration TB (ms) |
| :--- | :---: | :---: | :---: |
| `Non-VPC-Minimal` (`lambda-opt-py-x86`) | 103.8 ms | 501.2 ms | 476.4 ms |
| `Non-VPC-Heavy10MB` (`lambda-opt-py-heavy`) | 84.9 ms | 473.9 ms | 457.5 ms |
| `VPC-Attached` (`lambda-opt-py-vpc`) | 79.3 ms | 472.6 ms | 450.3 ms |
- Nhận xét: Nhờ cơ chế Hyperplane ENI hiện đại của AWS Lambda (khởi tạo ENI từ lúc deploy hàm), Cold Start của hàm gắn trong VPC (`79.3 ms`) không còn chậm hơn Non-VPC (`103.8 ms`); ảnh hưởng chính nằm ở thời gian khởi tạo mạng khi deploy/cập nhật cấu hình.
### 3.3. Smoke Test và Nhóm C - Java 21 SnapStart và Kiểm chứng Provisioned Concurrency 
- Hoàn thiện Smoke Test Lambda (`lambda-smoke-test-thuan`, Python 3.12, `128 MB`) xác thực `LabRole` và xuất log CloudWatch `REPORT`.
- Triển khai Java 21 (Corretto) cùng workload SHA-256 `200,000` vòng + khối khởi tạo tĩnh (static initialization block) ở `512 MB` gồm 2 biến thể: `lambda-opt-java-nosnap` (SnapStart OFF) và `lambda-opt-java-snapstart` (SnapStart ON, `ApplyOn=PublishedVersions`, xuất bản 5 phiên bản `v2 → v6` qua Alias `prod`), đo 5 lượt Cold Start/biến thể (`benchmarks/results/java_snapstart_pc_results.csv`).

| Biến thể (`512 MB`, Java 21, `n = 5`) | Init TB (ms) | Restore TB (ms) | Duration TB (ms) | End-to-End Cold Start TB (ms) | Billed Duration TB (ms) | Compute Cost / 1M Cold Starts |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| `java21-nosnap` (SnapStart OFF) | 506.82 ms | 0.00 ms | 800.44 ms | 1,307.26 ms | 1,307.80 ms | $10.90 |
| `java21-snapstart` (SnapStart ON) | 0.00 ms | 753.44 ms | 845.62 ms | 1,599.06 ms (+22.3%) | 1,047.80 ms (-19.88%) |  $8.73 (-$2.17) |

- Nhận xét kỹ thuật:
  - Về chi phí tính phí (Billing): Bật SnapStart loại bỏ hoàn toàn `Init Duration` (`506.82 ms → 0.00 ms`), giúp giảm 19.88% `Billed Duration` (`1,307.80 → 1,047.80 ms`, tiết kiệm `$2.17 / 1M Cold Starts`) do AWS chỉ tính phần phụ trội của `Restore Duration` vượt ngưỡng miễn phí.
  - Về độ trễ đầu cuối (End-to-End Cold Start Latency): Khi cộng đủ mọi thành phần thời gian, bản SnapStart (`Restore 753.44 + Duration 845.62 = 1,599.06 ms`) chậm hơn `+291.80 ms` (`+22.3%`) so với bản không SnapStart (`Init 506.82 + Duration 800.44 = 1,307.26 ms`). Nguyên nhân là hàm thực nghiệm dùng Java thuần gọn nhẹ có `Init Duration` nhỏ (`~507 ms < Restore ~753 ms`); trên thực tế, SnapStart chỉ giúp cắt giảm độ trễ End-to-End rõ rệt đối với ứng dụng Java có pha khởi tạo nặng (`Init > 1,000–5,000 ms` như Spring Boot, Hibernate, AWS SDK lớn).
- Xác minh Provisioned Concurrency & Ràng buộc SCP: Xây dựng `scripts/run_pc_safe.sh` (`concurrency = 2 ≤ 10`, timeout 3 phút, auto-cleanup); AWS trả về `AccessDeniedException` do Service Control Policy `p-wqwm01k5` chặn quyền `lambda:PutProvisionedConcurrencyConfig` trên Learner Lab. Đã lưu log CLI (`evidence/week2/pc-deleted-verification.txt`) và ảnh Console (`evidence/week2/pc-deleted-console.png`) xác nhận `ProvisionedConcurrencyConfigs: []` (`= 0`).
- 4 Commit minh chứng của Thuần:
  - Commit 1 - Smoke Test Lambda và CloudWatch `REPORT`: https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/e829b02a7a4c82c2735dd23d88e2003ec0501c06
  - Commit 2 - Mã nguồn Java 21 SHA-256 và script deploy SnapStart: https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/f24a2f9ecd8e0373850b03e57a4375321411378e
  - Commit 3 - Gắn tag chuẩn, `LabRole` và xác thực cấu hình Alias SnapStart: https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/9f032318398e6f614a6bc18c5fe7f8a8bfdb75ce
  - Commit 4 - Benchmark Java SnapStart vs No-SnapStart và minh chứng SCP Provisioned Concurrency: https://github.com/duyphucta06-ctrl/lambda-performance_cost-optimization/commit/f9d05996fa9d89819ad5a46bcd7103c15fb503cb

## 4. Quản lý chi phí và Kế hoạch Tuần 3
- Chi phí Tuần 2: `$0.00`(kiểm chứng qua `evidence/week2/billing-week2.png`; toàn bộ lượt chạy Lambda trong ngưỡng tối thiểu, Provisioned Concurrency = 0, không tạo NAT Gateway).
- Kế hoạch Tuần 3: Cập nhật sơ đồ kiến trúc tổng thể, tích hợp AWS Step Functions (Lambda Power Tuning), dựng CloudWatch Dashboard và vẽ biểu đồ trực quan Chi phí vs. Độ trễ cho cả 3 runtime (Python, Node.js, Java), hoàn thiện bảo mật và IaC tự động hóa.

AI hỗ trợ
Geminni
Pro
Prompt
[Tạ Nguyễn Duy Phúc]
1.Phân tích nhận xét duyệt Tuần 1 của GVHD và đặc tả đề tài Projectcuoiki.txt, lập kế hoạch và phân công Tuần 2 cho 2 thành viên (Nhóm A Memory Tuning, Nhóm B Cold Start VPC/Heavy 10MB, Nhóm C Java 21 SnapStart avf Provisioned Concurrency).
Hướng dẫn viết bản nháp và nâng cấp mã nguồn Lambda Python 3.12 (lambdas/python/handler.py) và Node.js 20.x (lambdas/nodejs/index.mjs) cùng workload SHA-256 (200,000 vòng).
2.Viết script deploy AWS CLI trên CloudShell (deploy_py_lambda.sh, deploy_node_and_coldstart.sh) gắn VPC Tuần 1, LabRole, tags Project/Owner và script benchmarks/run_benchmark.py tự động đo Memory Tuning/Cold Start và trích xuất dòng REPORT từ CloudWatch Logs.
3.Xử lý lỗi Git rebase/autostash conflict (README.md), kiểm tra lỗi AccessDenied khi upload S3 chéo tài khoản và đối chiếu, chuẩn hóa Báo cáo Tuần 2 theo lịch sử commit và ảnh minh chứng của cả 2 thành viên.

[Phạm Như Thuần] 
5. Gửi kết quả cat benchmarks/results/java_snapstart_pc_results.csv xác nhận đủ 10 lượt đo Java 21 (nosnap vs snapstart) và xin hướng dẫn thử nghiệm Provisioned Concurrency (PC). 6. Hỏi gỡ lỗi treo script PC ("sao chạy từ phút 22 tới 34 rồi chưa xong vậy") và gửi ảnh No Provisioned Concurrency Config found / ProvisionedConcurrencyConfigs: [] để xác minh an toàn tài khoản. 7. Gửi log chạy ./scripts/run_pc_safe.sh báo lỗi AccessDeniedException (SCP p-wqwm01k5) và ảnh pc-deleted-verification.txt + tổng 11 dòng CSV để chốt bằng chứng CLI. 8. Hỏi định vị mục Concurrency ("concurrency chỗ nào") và Billing ("sao không thấy billing and..") trên AWS Console (giao diện tiếng Việt / tiếng Pháp), xử lý lỗi mv: cannot stat khi đổi tên ảnh và rà soát output list-tags / list-provisioned-concurrency-configs của 3 hàm Lambda trước khi chốt commit f9d0599.

AI tạo ra
[Tạ Nguyễn Duy Phúc]
Đề xuất workload CPU-bound chuẩn (SHA-256 200,000 vòng) dùng chung cho Python, Node.js và Java để so sánh công bằng hiệu năng và chi phí.
Tạo bản nháp ban đầu cho handler.py (commit e72e10a) và index.mjs (commit 92088b9), gợi ý nâng cấp đo cold_start, arch, compute_ms, input guard và JSON logging.
Tạo mẫu script Bash/AWS CLI deploy 5 hàm Lambda và script Python boto3 (run_benchmark.py) tự đổi RAM, ép Cold Start và parse dòng REPORT từ CloudWatch.
Góp ý rà soát Báo cáo Tuần 2 (phát hiện ngược Account ID, sửa lỗi thiếu dấu gạch dưới ở 4 link commit trong PDF Nhóm C, tổng hợp bảng trung bình từ ảnh CloudShell và chuẩn hóa thông tin SCP Provisioned Concurrency).

[Phạm Như Thuần]
Xác nhận cấu trúc 10 dòng dữ liệu chuẩn trong java_snapstart_pc_results.csv và đề xuất quy trình đo PC an toàn.
Chẩn đoán nguy cơ kẹt vòng lặp while true, hướng dẫn ngắt Ctrl + C và tạo script scripts/run_pc_safe.sh có timeout 3 phút kèm auto-cleanup bảo vệ credit Learner Lab.
Giải thích lỗi AccessDeniedException do chính sách tổ chức SCP p-wqwm01k5 của Learner Lab chặn lambda:PutProvisionedConcurrencyConfig.
Hướng dẫn tìm mục "Phát hiện đồng thời và đệ quy" (Concurrency), trang "Factures" (Billing tiếng Pháp), lệnh đổi tên/di chuyển tệp ảnh vào evidence/week2/ và bộ lệnh kiểm tra Tags/PC.

SV đã sửa
[Tạ Nguyễn Duy Phúc]
Tách bạch rõ lịch sử Git giữa commit AI tạo và commit tự nâng cấp (e0895e9, fe15d0b), tự xử lý lỗi Git rebase/conflict, chuẩn hóa LF và triển khai thực tế toàn bộ 5 hàm Lambda (py-x86, py-arm64, node-x86, py-heavy 10MB, py-vpc gắn vào vpc-00026c67a48a9d582) bằng LabRole trên AWS CloudShell (us-east-1, Account 3814-9192-9808).
Trực tiếp chạy benchmarks/run_benchmark.py thu thập dữ liệu (week2_benchmark_results.csv, week2_cloudwatch_reports.log), chụp bộ 5 ảnh minh chứng Console/Tags/VPC/CloudShell/CloudWatch Logs (đủ Account ID, Region, Thời gian) đẩy ở commit 6853b9f, đối chiếu và tổng hợp Báo cáo Tuần 2 chuẩn hóa toàn bộ 12 link /commit/ trước giờ nộp.

[Phạm Như Thuần]
Trực tiếp triển khai và benchmark Java 21 SnapStart (5 lượt nosnap, 5 lượt snapstart) trên AWS Learner Lab (us-east-1, Account 9861-1379-8155), kịp thời ngắt script PC treo bằng Ctrl + C và chạy scripts/run_pc_safe.sh lưu bằng chứng chặn SCP p-wqwm01k5 vào evidence/week2/pc-deleted-verification.txt.
Thao tác trên AWS Console chụp ảnh xác nhận Độ đồng thời được phân bổ = 0 (pc-deleted-console.png) và Billing (billing-week2.png), khớp tên tệp ảnh đưa vào evidence/week2/.
Chạy list-tags và list-provisioned-concurrency-configs xác minh cả 3 hàm (lambda-smoke-test-thuan, lambda-opt-java-nosnap, lambda-opt-java-snapstart) gắn đủ Project=Lambda-Optimization, Owner=PhamNhuThuan và PC trống [], push trọn vẹn 8 tệp trong commit f9d0599 và viết báo cáo kỹ thuật Nhóm C.
