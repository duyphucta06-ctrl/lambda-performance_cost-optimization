# Kế hoạch Benchmark: AWS Lambda Performance & Cost Optimization

## 1. Mục tiêu & Giới hạn triển khai (AWS Learner Lab)
- **Region:** `us-east-1`
- **IAM Execution Role:** `LabRole` (không tự tạo IAM User/Role mới)
- **Tagging chuẩn:** `Project = Lambda-Optimization`, `Owner = DuyPhuc` (hoặc `<TenTV2>`)
- **Mục tiêu đo đạc:** Tìm điểm cân bằng tối ưu giữa **Hiệu năng (Latency / Init Duration)** và **Chi phí (GB-seconds + Requests)** thông qua 3 nhóm thực nghiệm.

---

## 2. Công thức tính chi phí AWS Lambda (`us-east-1`)
- **Phí Request:** `$0.20 / 1,000,000` requests
- **Phí Compute (`x86_64`):** `$0.0000166667` / GB-second
- **Phí Compute (`arm64` - Graviton2):** `$0.0000133334` / GB-second *(rẻ hơn ~20%)*
- **Công thức ước tính cho 1 lần chạy:**
  `Cost = (Memory_GB × Billed_Duration_sec × Unit_Price) + $0.0000002`
- **Quy tắc CPU:** AWS cấp phát vCPU tỷ lệ thuận với RAM (**`1,769 MB` ≈ 1 vCPU đầy đủ**).

---

## 3. Các kịch bản thực nghiệm (Triển khai Tuần 2–3)

### Kịch bản 1: Memory Tuning (Tối ưu RAM & Kiến trúc CPU)
- **Workload:** Hàm xử lý tác vụ CPU-bound (ví dụ: tính số nguyên tố / hash SHA-256 / xử lý JSON lớn).
- **Cấu hình thử nghiệm:**
  - Các mức RAM: `128 MB`, `256 MB`, `512 MB`, `1024 MB`, `1769 MB`, `2048 MB`.
  - So sánh 2 kiến trúc: `x86_64` vs. `arm64` (Graviton2).
- **Kỳ vọng:** Tăng RAM giúp giảm mạnh `Duration` → tổng chi phí (`GB-seconds`) giảm hoặc tương đương nhưng tốc độ nhanh hơn nhiều.

### Kịch bản 2: Cold Starts Analysis (Phân tích khởi động nguội)
- **So sánh:**
  1. **Cold Start vs. Warm Start** (bóc tách `Init Duration` và `Duration`).
  2. **Non-VPC Lambda vs. VPC-attached Lambda** (sử dụng VPC Multi-AZ nền tảng tạo ở Tuần 1, không dùng NAT Gateway).
  3. **Ảnh hưởng kích thước gói triển khai (Package Size):** Gói tối giản vs. gói có thư viện lớn.

### Kịch bản 3: AWS Lambda SnapStart
- **Runtime thử nghiệm:** `Java 21` (hoặc `Python 3.12+`) — so sánh **Tắt SnapStart** vs. **Bật SnapStart (`PublishedVersions`)**.
- **Lưu ý triển khai:** Bắt buộc `Publish Version` và gọi thông qua **Version / Alias** (SnapStart không áp dụng cho `$LATEST`).
- **Đánh giá chi phí:** So sánh `Restore Duration` so với `Init Duration` cũ, đồng thời lưu ý chính sách giá SnapStart giữa Java (miễn phí cache/restore) và Python/.NET (có phí lưu trữ/khôi phục snapshot nhỏ).

---

## 4. Chỉ số thu thập từ CloudWatch Logs
Trích xuất tự động từ dòng `REPORT` trong CloudWatch Logs Insights:
- `Init Duration` / `Restore Duration` (ms) — đo Cold Start / SnapStart
- `Duration` & `Billed Duration` (ms) — đo tốc độ thực thi & tính tiền
- `Memory Size` vs. `Max Memory Used` (MB) — phát hiện thừa/thiếu RAM
- Thống kê phân vị: **P50, P95, P99 Latency** và **Cost per 1M invocations**.