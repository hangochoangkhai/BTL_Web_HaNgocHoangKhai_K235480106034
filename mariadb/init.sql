CREATE DATABASE IF NOT EXISTS quanly_sinhvien
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE quanly_sinhvien;

CREATE TABLE IF NOT EXISTS bang_diem (
    id INT AUTO_INCREMENT PRIMARY KEY,
    ma_sv VARCHAR(20) NOT NULL UNIQUE,
    ho_ten VARCHAR(100) NOT NULL,
    lop VARCHAR(30) NOT NULL,
    diem_cc DECIMAL(4,2) NOT NULL,
    diem_gk DECIMAL(4,2) NOT NULL,
    diem_ck DECIMAL(4,2) NOT NULL,
    ngay_cap_nhat TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

INSERT INTO bang_diem (ma_sv, ho_ten, lop, diem_cc, diem_gk, diem_ck) VALUES
('K235480106034', 'Hà Ngọc Hoàng Khải', 'K59.KMT', 9.5, 8.5, 9.0),
('K235480106001', 'Nguyễn Văn An', 'K59.KMT', 9.0, 7.5, 8.0),
('K235480106012', 'Trần Thị Bình', 'K59.KMT', 8.0, 6.5, 7.0),
('K235480106025', 'Lê Minh Cường', 'K59.KMT', 7.0, 5.0, 4.5),
('K235480106039', 'Phạm Thu Hà', 'K59.KMT', 6.0, 3.5, 3.0)
ON DUPLICATE KEY UPDATE ho_ten = VALUES(ho_ten);
