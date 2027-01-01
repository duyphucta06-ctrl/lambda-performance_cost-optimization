# AWS Lambda Performance & Cost Optimization (Serverless)

Đồ án Điện toán đám mây (4 tuần): **Lambda Performance and Cost Optimization: Memory Tuning, Cold Starts, SnapStart**.

## Thành viên nhóm
| Họ và tên | MSSV | Vai trò chính |
| :--- | :--- | :--- |
| Tạ Nguyễn Duy Phúc | `24139038` | Kiến trúc, Network (VPC), Benchmark & Quản lý Git |
| Phạm Như Thuần | `24139054` | IAM (`LabRole`), S3, Lambda & CloudWatch Monitoring |

## Ràng buộc AWS Learner Lab
- **Region:** `us-east-1`
- **IAM Role:** `LabRole` / `LabInstanceProfile` (không tự tạo IAM User/Role)
- **Tagging:** `Project: Lambda-Optimization`, `Owner: DuyPhuc`

## Cấu trúc thư mục
- `docs/`: Sơ đồ kiến trúc (`.drawio`, `.png`), kế hoạch benchmark, tài liệu báo cáo.
- `scripts/`: Bash/AWS CLI script triển khai & kiểm tra hạ tầng nền tảng.
- `lambdas/`: Mã nguồn các hàm AWS Lambda (Memory Tuning, VPC vs Non-VPC, SnapStart).
- `benchmarks/`: Script chạy đo đạc hiệu năng & dữ liệu kết quả.
- `evidence/`: Ảnh chụp màn hình minh chứng Console/CloudShell theo từng tuần.
- **Video Demo (≤ 10 phút):** https://youtu.be/PciAmRckvqs
- **Báo cáo Tổng kết Cuối khóa:** [docs/BaoCaoTongKet_CuoiKhoa.md](docs/BaoCaoTongKet_CuoiKhoa.md)
