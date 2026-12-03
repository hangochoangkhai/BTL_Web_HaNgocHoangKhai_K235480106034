# BÀI TẬP LỚN — LẬP TRÌNH WEB

## THÔNG TIN SINH VIÊN (TRANG 1)

| Hạng mục | Nội dung |
|---|---|
| **Họ và tên** | Hà Ngọc Hoàng Khải |
| **Mã sinh viên** | K235480106034 |
| **Lớp** | K59.KMT |
| **Tên học phần** | Lập trình Web |
| **Tên dự án** | `BTL_Web_HaNgocHoangKhai_K235480106034` |
| **Tên miền triển khai (Website 1 + API)** | `https://web1.randomeveryday.id.vn` |
| **Tên miền triển khai (Website 2)** | `https://web2.randomeveryday.id.vn` |
| **Kho lưu trữ mã nguồn (GitHub Public)** | `https://github.com/hangochoangkhai/BTL_Web_HaNgocHoangKhai_K235480106034` |

### Tóm tắt mục tiêu và công nghệ sử dụng

Bài tập lớn thực hiện xây dựng hoàn chỉnh một hệ thống Web đa tên miền chạy trên hạ tầng container hóa (Microservices), kết hợp công bố ra Internet an toàn bằng **Cloudflare Tunnel** và xây dựng **RESTful API** phía Backend bằng **Node-RED** giao tiếp với Frontend qua **Nginx Reverse Proxy**:

- **Hệ điều hành ảo hóa:** Windows Subsystem for Linux 2 (**WSL2 — Ubuntu 26.04.1 LTS**).
- **Điều phối container:** **Docker Engine 29.8.1** và **Docker Compose v5.5.1**.
- **Các dịch vụ triển khai (05 containers):** `nginx:alpine`, `mariadb:11`, `phpmyadmin:latest`, `nodered/node-red:latest`, `cloudflare/cloudflared:latest`.
- **Tên miền thật & Bảo mật HTTPS:** Tên miền `randomeveryday.id.vn` quản lý DNS trên Cloudflare, định tuyến 02 tên miền phụ (`web1`, `web2`) qua Cloudflare Named Tunnel (`btl-web`).

### Kiến trúc tổng thể hệ thống

```text
Người dùng (Internet - HTTPS)
        │
        ▼
Cloudflare Edge & Tunnel (Named Tunnel: btl-web)
        │
        ▼
Container cloudflared (btl_cloudflared)
        │
        ▼
Nginx Reverse Proxy / Virtual Host (btl_nginx)
   ├──► web1.randomeveryday.id.vn/        ──► Website 1 (Frontend HTML/JS)
   ├──► web1.randomeveryday.id.vn/api/... ──► proxy_pass http://nodered:1880/api/
   └──► web2.randomeveryday.id.vn/        ──► Website 2 (Trang thông tin độc lập)

Mạng nội bộ Docker (btl_network):
   • btl_mariadb <──► btl_phpmyadmin (Quản trị CSDL qua cổng 8081)
   • btl_nodered                     (Xử lý RESTful API trên cổng 1880)
```

---

# CHƯƠNG 1: XÂY DỰNG HẠ TẦNG MÁY CHỦ VÀ TRIỂN KHAI ĐA TÊN MIỀN

## 1.1. Thiết lập môi trường hệ điều hành Linux (WSL2) và Docker

Để triển khai đồng bộ các dịch vụ Web theo mô hình máy chủ Linux mà vẫn thuận tiện thao tác trên máy trạm Windows, hệ thống sử dụng **WSL2 (Ubuntu 26.04.1 LTS)** làm nền tảng hệ điều hành ảo hóa.

**Quy trình cài đặt và kiểm tra môi trường:**

1. **Khởi tạo môi trường Ubuntu trên WSL2:** Cài đặt bản phân phối Ubuntu trên Windows thông qua WSL2 (`wsl --install -d Ubuntu`) và thiết lập tài khoản quản trị (`hoangkhai`).
2. **Cài đặt Docker Engine & Docker Compose plugin:** Cập nhật kho gói `apt`, cài đặt `docker-ce`, `docker-ce-cli`, `containerd.io` và `docker-compose-plugin` theo tài liệu chính thức của Docker cho Ubuntu.
3. **Kiểm tra trạng thái hệ điều hành và công cụ điều phối container:**

```bash
lsb_release -a
docker --version
docker compose version
```

Kết quả thực tế cho thấy hệ điều hành đạt `Ubuntu 26.04.1 LTS`, `Docker version 29.8.1` và `Docker Compose version v5.5.1`.

**Hình 1.1 — Kiểm tra hệ điều hành Ubuntu (WSL2), Docker và Docker Compose:**

![Kiểm tra Linux và Docker](images/01_linux_docker.png)

---

## 1.2. Cấu trúc thư mục dự án và tệp cấu hình môi trường

Toàn bộ dự án được tổ chức trong thư mục gốc mang tên và mã sinh viên `BTL_Web_HaNgocHoangKhai_K235480106034`:

```text
BTL_Web_HaNgocHoangKhai_K235480106034/
├── docker-compose.yml       # Khai báo 05 dịch vụ microservices, network và volume
├── .env.example             # Mẫu biến môi trường (Token Tunnel, thông tin MariaDB)
├── .gitignore               # Loại trừ .env chứa token bí mật khi đẩy lên GitHub
├── nginx/
│   └── default.conf         # Cấu hình Virtual Host (2 domain) và Reverse Proxy /api/
├── nodered/
│   └── flows.json           # Flow RESTful API Node-RED (GET & POST /api/diem)
├── mariadb/
│   └── init.sql             # Script tự động tạo CSDL quanly_sinhvien & bảng bang_diem
├── website1/
│   └── index.html           # Giao diện Website 1 (Quản lý điểm + tích hợp fetch API)
├── website2/
│   └── index.html           # Giao diện Website 2 (Hồ sơ sinh viên & trạng thái dịch vụ)
├── images/                  # Thư mục lưu toàn bộ ảnh chụp màn hình minh chứng
└── README.md                # Tài liệu báo cáo chi tiết
```

Tệp mẫu `.env.example` (sao chép sang `.env` trước khi khởi chạy để điền Token thật):

```env
CLOUDFLARE_TUNNEL_TOKEN=DAN_TUNNEL_TOKEN_CUA_BAN_VAO_DAY
MARIADB_ROOT_PASSWORD=root123456
MARIADB_DATABASE=quanly_sinhvien
MARIADB_USER=svuser
MARIADB_PASSWORD=svpass123
```

---

## 1.3. Triển khai hệ thống dịch vụ (Microservices) với Docker Compose

### Bảng tổng hợp 05 dịch vụ trong cụm

| Tên dịch vụ | Container | Image | Cổng ánh xạ (Host:Container) | Vai trò chính |
|---|---|---|---|---|
| `nginx` | `btl_nginx` | `nginx:alpine` | `8080:80` | Web Server đa tên miền & Reverse Proxy |
| `mariadb` | `btl_mariadb` | `mariadb:11` | `3306` (nội bộ) | Hệ quản trị cơ sở dữ liệu lưu bảng điểm |
| `phpmyadmin` | `btl_phpmyadmin` | `phpmyadmin:latest` | `8081:80` | Giao diện Web quản trị MariaDB |
| `nodered` | `btl_nodered` | `nodered/node-red:latest` | `1880:1880` | Backend xử lý RESTful API |
| `cloudflared` | `btl_cloudflared` | `cloudflare/cloudflared:latest` | Outbound Tunnel | Kết nối bảo mật ra Internet |

### Cấu hình tệp `docker-compose.yml`

Tệp `docker-compose.yml` khởi chạy đồng thời cả 05 dịch vụ trên cùng mạng cầu nối tùy biến `btl_network` (giúp các container phân giải tên lẫn nhau qua DNS nội bộ như `nginx`, `mariadb`, `nodered`):

```yaml
services:
  nginx:
    image: nginx:alpine
    container_name: btl_nginx
    ports:
      - "8080:80"
    volumes:
      - ./nginx/default.conf:/etc/nginx/conf.d/default.conf:ro
      - ./website1:/usr/share/nginx/website1:ro
      - ./website2:/usr/share/nginx/website2:ro
    depends_on:
      - nodered
    networks:
      - btl_network
    restart: unless-stopped

  mariadb:
    image: mariadb:11
    container_name: btl_mariadb
    environment:
      MARIADB_ROOT_PASSWORD: ${MARIADB_ROOT_PASSWORD:-root123456}
      MARIADB_DATABASE: ${MARIADB_DATABASE:-quanly_sinhvien}
      MARIADB_USER: ${MARIADB_USER:-svuser}
      MARIADB_PASSWORD: ${MARIADB_PASSWORD:-svpass123}
    volumes:
      - mariadb_data:/var/lib/mysql
      - ./mariadb/init.sql:/docker-entrypoint-initdb.d/init.sql:ro
    networks:
      - btl_network
    restart: unless-stopped

  phpmyadmin:
    image: phpmyadmin:latest
    container_name: btl_phpmyadmin
    environment:
      PMA_HOST: mariadb
      PMA_PORT: 3306
    ports:
      - "8081:80"
    depends_on:
      - mariadb
    networks:
      - btl_network
    restart: unless-stopped

  nodered:
    image: nodered/node-red:latest
    container_name: btl_nodered
    ports:
      - "1880:1880"
    volumes:
      - nodered_data:/data
      - ./nodered/flows.json:/data/flows.json
    networks:
      - btl_network
    restart: unless-stopped

  cloudflared:
    image: cloudflare/cloudflared:latest
    container_name: btl_cloudflared
    command: tunnel --no-autoupdate run
    environment:
      TUNNEL_TOKEN: ${CLOUDFLARE_TUNNEL_TOKEN}
    depends_on:
      - nginx
    networks:
      - btl_network
    restart: unless-stopped

volumes:
  mariadb_data:
  nodered_data:

networks:
  btl_network:
    driver: bridge
```

### Khởi tạo cơ sở dữ liệu mẫu (`mariadb/init.sql`)

Khi container `btl_mariadb` khởi tạo lần đầu, tệp `init.sql` tự động tạo cơ sở dữ liệu `quanly_sinhvien` (bảng mã `utf8mb4_unicode_ci`), bảng `bang_diem` và nạp sẵn 05 bản ghi sinh viên:

```sql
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
```

### Khởi chạy và kiểm tra cụm dịch vụ

```bash
cp .env.example .env
# Mở .env và dán CLOUDFLARE_TUNNEL_TOKEN thật từ Cloudflare Zero Trust
sudo docker compose up -d
sudo docker compose ps
```

**Hình 1.2 — Trạng thái 05 container Docker đang vận hành (`Up`):**

![Trạng thái 5 container Docker](images/02_docker_compose_ps.jpg)

Truy cập `http://localhost:8081` để kiểm tra phpMyAdmin kết nối tới `btl_mariadb` bằng tài khoản `svuser` và kiểm tra bảng `bang_diem`:

**Hình 1.3 — Giao diện phpMyAdmin truy vấn bảng `bang_diem` trong MariaDB:**

![phpMyAdmin kết nối MariaDB](images/03_phpmyadmin_mariadb.jpg)

---

## 1.4. Cấu hình Nginx Virtual Host (Multi-domain) và Cloudflare Tunnel

### Cấu hình Virtual Host trong `nginx/default.conf`

Nginx sử dụng chỉ thị `server_name` để phân biệt yêu cầu HTTP dựa trên tiêu đề `Host` mà Cloudflare Tunnel chuyển vào:

- `web1.randomeveryday.id.vn` → phục vụ giao diện Website 1 tại `/usr/share/nginx/website1` và định tuyến các yêu cầu `/api/` sang `http://nodered:1880/api/`.
- `web2.randomeveryday.id.vn` → phục vụ giao diện Website 2 độc lập tại `/usr/share/nginx/website2`.

```nginx
server {
    listen 80;
    server_name web1.randomeveryday.id.vn;

    root /usr/share/nginx/website1;
    index index.html;

    location / {
        try_files $uri $uri/ =404;
    }

    # Reverse Proxy cho RESTful API Node-RED (tránh lỗi CORS và Mixed Content)
    location /api/ {
        proxy_pass http://nodered:1880/api/;
        proxy_http_version 1.1;

        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}

server {
    listen 80;
    server_name web2.randomeveryday.id.vn;

    root /usr/share/nginx/website2;
    index index.html;

    location / {
        try_files $uri $uri/ =404;
    }
}
```

### Cấu hình Cloudflare Named Tunnel

1. Đưa tên miền `randomeveryday.id.vn` lên Cloudflare (cấu hình Nameserver `amir.ns.cloudflare.com` và `betty.ns.cloudflare.com` cho tới khi trạng thái Active).
2. Trong **Cloudflare Dashboard → Networking → Tunnels**, tạo Named Tunnel tên `btl-web`, lấy `TUNNEL_TOKEN` điền vào `.env` để container `btl_cloudflared` kết nối ra Cloudflare Edge (`Status: Healthy`).
3. Trong tab **Routes** của Tunnel `btl-web`, khai báo 02 **Published application** trỏ về cùng đích nội bộ `http://nginx:80`:
   - `web1.randomeveryday.id.vn` → `http://nginx:80`
   - `web2.randomeveryday.id.vn` → `http://nginx:80`

**Hình 1.4 — Cloudflare Tunnel `btl-web` trạng thái `Healthy` với 02 Public Hostname:**

![Cấu hình Cloudflare Tunnel](images/04_cloudflare_tunnel.jpg)

### Kiểm chứng 02 Website hoạt động độc lập qua tên miền thật

Cả hai giao diện đều hiển thị đầy đủ thông tin sinh viên thực hiện (**Hà Ngọc Hoàng Khải**, MSV **K235480106034**, Lớp **K59.KMT**, Học phần **Lập trình Web**) khi truy cập từ Internet qua HTTPS:

**Hình 1.5 — Giao diện Website 1 truy cập qua `https://web1.randomeveryday.id.vn`:**

![Website 1 qua tên miền thật](images/05_website1_domain.jpg)

**Hình 1.6 — Giao diện Website 2 truy cập qua `https://web2.randomeveryday.id.vn`:**

![Website 2 qua tên miền thật](images/06_website2_domain.png)

---

## 1.5. Tổng kết và bài học kinh nghiệm (Chương 1)

1. **Các lỗi kỹ thuật đã gặp và phương pháp khắc phục:**
   - **Lỗi `permission denied` khi kết nối `/var/run/docker.sock` trong WSL Ubuntu:** Tài khoản người dùng thường (`hoangkhai`) chưa được thêm vào nhóm `docker`. Khắc phục bằng cách chạy lệnh với quyền `sudo docker compose ...` (hoặc thêm user vào nhóm `docker` qua `sudo usermod -aG docker $USER`).
   - **Lỗi không định tuyến được từ Cloudflare Tunnel vào Nginx khi thiếu giao thức trong Service URL:** Trên giao diện Cloudflare Routes mới, nếu chỉ nhập `nginx:80` mà thiếu tiền tố `http://`, hệ thống không xác định được giao thức đích. Khắc phục bằng cách nhập đầy đủ `http://nginx:80` cho cả `web1.randomeveryday.id.vn` và `web2.randomeveryday.id.vn`, đồng thời đảm bảo cả 5 container nằm chung mạng `btl_network`.
   - **Lỗi Nginx phục vụ nhầm website khi truy cập sub-domain 2:** Nếu `server_name` không khớp với hostname khai báo trên Cloudflare, Nginx sẽ rơi về server block đầu tiên. Khắc phục bằng cách đồng bộ chính xác `server_name web1.randomeveryday.id.vn;` và `server_name web2.randomeveryday.id.vn;` trong `nginx/default.conf`.
2. **Kiến thức rút ra:**
   - Hiểu rõ cơ chế Docker Compose networking (các container giao tiếp trực tiếp qua tên dịch vụ nội bộ thay vì IP động).
   - Nắm vững cách cấu hình Virtual Host trên Nginx theo `Host` header và phương pháp đưa dịch vụ nội bộ ra Internet an toàn với SSL/TLS qua Cloudflare Tunnel mà không cần mở port modem hay thuê VPS có IP tĩnh.

---

# CHƯƠNG 2: XÂY DỰNG VÀ TÍCH HỢP DỊCH VỤ API

## 2.1. Thiết kế và phát triển Backend RESTful API bằng Node-RED

Dịch vụ Backend được xây dựng trong tệp `nodered/flows.json` sử dụng bộ ba node tiêu chuẩn `http in` → `function` → `http response` để cung cấp 02 endpoint phục vụ bài toán **Quản lý và Thống kê điểm sinh viên**:

| Phương thức | Endpoint | Tham số / Body | Chức năng xử lý |
|---|---|---|---|
| `GET` | `/api/diem` | `?q=...&xeploai=...&sort=desc` (hoặc `asc`) | Lọc theo tên/MSV, lọc theo xếp loại, sắp xếp điểm, tính thống kê lớp |
| `POST` | `/api/diem` | JSON `{ma_sv, ho_ten, lop, diem_cc, diem_gk, diem_ck}` | Kiểm tra hợp lệ điểm `[0..10]`, thêm mới hoặc cập nhật sinh viên |

### Thuật toán xử lý dữ liệu và thống kê

1. **Tính điểm tổng kết hệ 10:**
   $$\text{DiemTK} = \text{round}(0.1 \times \text{CC} + 0.3 \times \text{GK} + 0.6 \times \text{CK}, 2)$$
2. **Quy đổi điểm chữ, thang điểm 4 và xếp loại học lực:**
   - $\ge 9.0$: `A+` (4.0 — Xuất sắc)
   - $8.5 - 8.99$: `A` (4.0 — Giỏi); $8.0 - 8.49$: `B+` (3.5 — Giỏi)
   - $7.0 - 7.99$: `B` (3.0 — Khá)
   - $5.5 - 6.99$: `C` / `C+` (2.0–2.5 — Trung bình)
   - $4.0 - 5.49$: `D` / `D+` (1.0–1.5 — Trung bình yếu)
   - $< 4.0$: `F` (0.0 — Kém / Học lại)
3. **Thống kê toàn lớp:** Tự động tính `tong_sv`, `so_dat`, `so_hoc_lai`, `ty_le_dat` (%), `diem_tb_lop`, `diem_cao_nhat` và `thu_khoa`.

### Mã nguồn hàm xử lý trong node `function` (`GET /api/diem`)

```javascript
function tinhKetQua(sv) {
    const cc = Number(sv.diem_cc);
    const gk = Number(sv.diem_gk);
    const ck = Number(sv.diem_ck);
    const diem_tk = Math.round((cc * 0.1 + gk * 0.3 + ck * 0.6) * 100) / 100;

    let diem_chu = "F", diem_he4 = 0.0, xep_loai = "Kém (Học lại)", ma_xep_loai = "Kem";
    if (diem_tk >= 9.0) { diem_chu = "A+"; diem_he4 = 4.0; xep_loai = "Xuất sắc"; ma_xep_loai = "XuatSac"; }
    else if (diem_tk >= 8.5) { diem_chu = "A"; diem_he4 = 4.0; xep_loai = "Giỏi"; ma_xep_loai = "Gioi"; }
    else if (diem_tk >= 8.0) { diem_chu = "B+"; diem_he4 = 3.5; xep_loai = "Giỏi"; ma_xep_loai = "Gioi"; }
    else if (diem_tk >= 7.0) { diem_chu = "B"; diem_he4 = 3.0; xep_loai = "Khá"; ma_xep_loai = "Kha"; }
    else if (diem_tk >= 6.5) { diem_chu = "C+"; diem_he4 = 2.5; xep_loai = "Trung bình"; ma_xep_loai = "TrungBinh"; }
    else if (diem_tk >= 5.5) { diem_chu = "C"; diem_he4 = 2.0; xep_loai = "Trung bình"; ma_xep_loai = "TrungBinh"; }
    else if (diem_tk >= 5.0) { diem_chu = "D+"; diem_he4 = 1.5; xep_loai = "Trung bình yếu"; ma_xep_loai = "Yeu"; }
    else if (diem_tk >= 4.0) { diem_chu = "D"; diem_he4 = 1.0; xep_loai = "Trung bình yếu"; ma_xep_loai = "Yeu"; }

    return {
        ...sv, diem_cc: cc, diem_gk: gk, diem_ck: ck,
        diem_tk, diem_chu, diem_he4, xep_loai, ma_xep_loai,
        trang_thai: diem_tk >= 4.0 ? "Đạt" : "Học lại"
    };
}
```

**Hình 2.1 — Giao diện Flow Node-RED (`GET /api/diem` và `POST /api/diem`):**

![Node-RED Flow API Quản lý điểm](images/07_nodered_flow.png)

---

## 2.2. Định tuyến API qua Nginx Reverse Proxy (Tránh CORS & Mixed Content)

Trong `nginx/default.conf`, khối `location /api/` được cấu hình để chuyển tiếp mọi yêu cầu API từ Client sang container Node-RED nội bộ:

```nginx
location /api/ {
    proxy_pass http://nodered:1880/api/;
    proxy_http_version 1.1;

    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
}
```

**Phân tích cơ chế bảo mật:**

- **Same-Origin (Chống lỗi CORS):** Khi Website 1 chạy tại `https://web1.randomeveryday.id.vn` và JavaScript gọi `fetch("/api/diem")`, cả trang web và API dùng chung giao thức (`https`), chung tên miền (`web1.randomeveryday.id.vn`) và chung cổng mặc định (`443`). Trình duyệt xác nhận cùng nguồn nên không bị chặn bởi chính sách CORS.
- **Chống lỗi Mixed Content:** Trình duyệt hiện đại chặn mọi trang `https://` cố gắng gọi API qua `http://` không mã hóa (như gọi thẳng `http://...:1880`). Nhờ Nginx đứng làm Reverse Proxy phía sau Cloudflare Tunnel, kết nối từ trình duyệt tới Edge luôn là HTTPS, còn Nginx chuyển tiếp nội bộ sang `http://nodered:1880` trong mạng Docker riêng biệt.

**Hình 2.2 — Kết quả JSON trả về khi truy cập trực tiếp `https://web1.randomeveryday.id.vn/api/diem`:**

![Kết quả JSON từ API qua tên miền thật](images/08_api_json_response.png)

---

## 2.3. Tích hợp Frontend JavaScript (`fetch API`) trên Website 1

Trang `website1/index.html` sử dụng `fetch API` với cú pháp `async/await` để kết nối trực tiếp tới `/api/diem`:

1. Tự động tải danh sách sinh viên và 04 thẻ thống kê tổng quan ngay khi mở trang.
2. Hỗ trợ tìm kiếm theo từ khóa, lọc theo xếp loại, sắp xếp tăng/giảm và gửi biểu mẫu `POST /api/diem` để thêm hoặc cập nhật điểm tức thì.
3. Sử dụng `document.createElement` và `textContent` khi dựng bảng dữ liệu nhằm tránh rủi ro chèn mã HTML (XSS), đồng thời hiển thị khối JSON phản hồi thực tế ngay bên dưới bảng.

**Đoạn mã JavaScript tiêu biểu (`website1/index.html`):**

```javascript
async function taiDanhSach() {
    const params = new URLSearchParams({
        q: searchInput.value.trim(),
        xeploai: filterRank.value,
        sort: sortOrder.value
    });

    const endpoint = "/api/diem?" + params.toString();
    const response = await fetch(endpoint);
    if (!response.ok) {
        throw new Error("HTTP " + response.status);
    }
    const data = await response.json();
    renderTable(data);
    jsonPreview.textContent = JSON.stringify(data, null, 2);
}

// Gửi thêm / cập nhật điểm sinh viên (POST /api/diem)
const response = await fetch("/api/diem", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(payload)
});
```

**Hình 2.3 — Giao diện Website 1 hiển thị bảng điểm từ API kèm DevTools tab Network:**

![Kết quả tích hợp Frontend gọi API](images/09_frontend_api_result.jpg)

---

## 2.4. Tổng kết và bài học kinh nghiệm (Chương 2)

1. **Các lỗi kỹ thuật đã gặp và phương pháp khắc phục:**
   - **Lỗi `502 Bad Gateway` tạm thời lúc container vừa khởi động:** Khi toàn bộ cụm vừa `up -d`, `btl_nginx` sẵn sàng trước `btl_nodered` khoảng 5–6 giây trong lúc Node-RED nạp `flows.json`, dẫn tới request API đầu tiên bị `Connection refused`. Khắc phục bằng cách chờ Node-RED hoàn tất nạp flow (`Started flows`) trước khi kiểm thử và khai báo `depends_on: nodered` trong `docker-compose.yml`.
   - **Mất dữ liệu mặc định nếu gọi `POST /api/diem` trước `GET /api/diem`:** Khi Node-RED vừa khởi động lại, biến `global.get("dssv")` chưa được nạp; hàm xử lý `POST` ban đầu khởi tạo mảng rỗng làm thiếu 5 sinh viên mẫu. Khắc phục bằng cách bổ sung hàm nạp sẵn danh sách mặc định ở cả nhánh `POST`.
   - **Tránh lỗi `CORS` và `Mixed Content` khi chạy HTTPS:** Đã loại bỏ hoàn toàn nguy cơ bị trình duyệt chặn request bằng cách định tuyến `/api/` qua Nginx Reverse Proxy và sử dụng đường dẫn tương đối `/api/diem` trong `fetch()`.
2. **Kiến thức rút ra:**
   - Nắm vững quy trình thiết kế RESTful API bằng Node-RED (`http in`, `function`, `http response`), tách biệt phần tính toán thuật toán ở Backend với phần hiển thị ở Frontend.
   - Hiểu sâu sắc vai trò của Reverse Proxy trong kiến trúc Web hiện đại: gom nhiều dịch vụ về một điểm truy cập duy nhất (Single Entry Point), ẩn cổng dịch vụ nội bộ và đảm bảo an toàn giao tiếp HTTPS.
