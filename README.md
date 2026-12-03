# BÀI TẬP LỚN

## Thông tin sinh viên (Trang 1)

- **Họ và tên:** Hà Ngọc Hoàng Khải
- **Mã sinh viên:** K235480106034
- **Lớp:** K59.KMT
- **Tên học phần:** Lập trình Web
- **Tên dự án:** `BTL_Web_HaNgocHoangKhai_K235480106034`
- **Tên miền triển khai thực tế:**
  - Website 1 (Quản lý điểm + API): `https://web1.randomeveryday.id.vn`
  - Website 2 (Thông tin hệ thống): `https://web2.randomeveryday.id.vn`

---

## Kiến trúc tổng thể hệ thống

```text
Người dùng (Internet - HTTPS)
        │
        ▼
Cloudflare Edge & Tunnel (Named Tunnel)
        │
        ▼
Container cloudflared (btl_cloudflared)
        │
        ▼
Nginx Reverse Proxy / Virtual Host (btl_nginx)
   ├──► web1.randomeveryday.id.vn/       ──► Website 1 (Frontend HTML/JS)
   ├──► web1.randomeveryday.id.vn/api/...──► proxy_pass http://nodered:1880/api/
   └──► web2.randomeveryday.id.vn/       ──► Website 2 (Trang thông tin độc lập)

Mạng nội bộ Docker (btl_network):
   • btl_mariadb <──► btl_phpmyadmin
   • btl_nodered
```

---

# BÀI TẬP 1: XÂY DỰNG HẠ TẦNG MÁY CHỦ VÀ TRIỂN KHAI ĐA TÊN MIỀN

## 1.1. Thiết lập môi trường Linux OS và Docker

- Môi trường ảo hóa sử dụng: **WSL2 (Ubuntu)** trên Windows (hoặc VMware/VirtualBox).
- Cài đặt **Docker Engine** và **Docker Compose plugin**.

Kiểm tra hệ điều hành và phiên bản Docker:

```bash
lsb_release -a
docker --version
docker compose version
```

**Minh chứng 1 — Kiểm tra hệ điều hành Ubuntu (WSL2), Docker và Docker Compose:**

![Kiểm tra Linux và Docker](images/01_linux_docker.png)

---

## 1.2. Cấu trúc thư mục dự án

```text
BTL_Web_HaNgocHoangKhai_K235480106034/
├── docker-compose.yml
├── .env.example
├── .gitignore
├── nginx/
│   └── default.conf
├── nodered/
│   └── flows.json
├── mariadb/
│   └── init.sql
├── website1/
│   └── index.html
├── website2/
│   └── index.html
├── images/
└── README.md
```

---

## 1.3. Triển khai Microservices bằng `docker-compose.yml`

Tệp `docker-compose.yml` khởi chạy đồng thời 05 dịch vụ: `nginx`, `mariadb`, `phpmyadmin`, `nodered`, `cloudflared` trên cùng mạng `btl_network`:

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

Khởi tạo cơ sở dữ liệu mẫu (`mariadb/init.sql`):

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

Khởi chạy toàn bộ dịch vụ trong WSL Ubuntu:

```bash
cp .env.example .env
# Mở .env và điền CLOUDFLARE_TUNNEL_TOKEN thật
sudo docker compose up -d
sudo docker compose ps
```

**Minh chứng 2 — Trạng thái 05 container Docker đang chạy (`Up`):**

![Trạng thái 5 container Docker](images/02_docker_compose_ps.jpg)

**Minh chứng 3 — Giao diện phpMyAdmin kết nối MariaDB (`quanly_sinhvien.bang_diem`):**

![phpMyAdmin kết nối MariaDB](images/03_phpmyadmin_mariadb.jpg)

---

## 1.4. Cấu hình Nginx đa tên miền (Virtual Host) và Cloudflare Tunnel

Cấu hình `nginx/default.conf` phân biệt 02 website độc lập bằng `server_name`:

- `web1.randomeveryday.id.vn` → phục vụ `/usr/share/nginx/website1` và chuyển tiếp `/api/` sang `nodered:1880`.
- `web2.randomeveryday.id.vn` → phục vụ `/usr/share/nginx/website2`.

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

Trên **Cloudflare Zero Trust → Networks → Tunnels**, cấu hình 02 **Public Hostname** trỏ cùng về `http://nginx:80`.

**Minh chứng 4 — Cấu hình Cloudflare Tunnel trạng thái `Healthy` với 02 Public Hostname:**

![Cấu hình Cloudflare Tunnel](images/04_cloudflare_tunnel.jpg)

**Minh chứng 5 — Truy cập Website 1 qua tên miền thật `https://web1.randomeveryday.id.vn`:**

![Website 1 qua tên miền thật](images/05_website1_domain.jpg)

**Minh chứng 6 — Truy cập Website 2 qua tên miền thật `https://web2.randomeveryday.id.vn`:**

![Website 2 qua tên miền thật](images/06_website2_domain.png)

---

## 1.5. Tổng kết và bài học kinh nghiệm (Bài tập 1)

1. **Lỗi kỹ thuật gặp phải và cách khắc phục:**
   - **Lỗi `permission denied` khi kết nối `/var/run/docker.sock` trong WSL Ubuntu:** Tài khoản người dùng thường (`hoangkhai`) chưa được thêm vào nhóm `docker`. Khắc phục bằng cách chạy lệnh với quyền `sudo docker compose ...` (hoặc thêm user vào nhóm `docker` bằng `sudo usermod -aG docker $USER`).
   - **Lỗi không định tuyến được từ Cloudflare Tunnel vào Nginx khi thiếu giao thức trong Service URL:** Trên giao diện Cloudflare Routes mới, nếu chỉ nhập `nginx:80` mà thiếu `http://`, hệ thống không hiểu giao thức đích. Khắc phục bằng cách nhập đầy đủ `http://nginx:80` cho cả `web1.randomeveryday.id.vn` và `web2.randomeveryday.id.vn`, đồng thời đảm bảo 5 container dùng chung mạng `btl_network`.
   - **Lỗi Nginx trả về sai website khi vào sub-domain 2:** Nếu thiếu cấu hình đúng `server_name` khớp với từng sub-domain, Nginx sẽ rơi về server block mặc định. Khắc phục bằng cách đồng bộ chính xác `server_name web1.randomeveryday.id.vn;` và `server_name web2.randomeveryday.id.vn;` trong `nginx/default.conf`.
2. **Kiến thức rút ra:**
   - Hiểu cơ chế hoạt động của Docker Compose networking (các container giao tiếp qua tên service nội bộ như `nginx`, `mariadb`, `nodered`).
   - Nắm được nguyên lý Virtual Host trên Nginx dựa theo `Host` header và cách triển khai dịch vụ nội bộ ra Internet an toàn với HTTPS qua Cloudflare Tunnel mà không cần mở port modem/router.

---

# BÀI TẬP 2: XÂY DỰNG VÀ TÍCH HỢP DỊCH VỤ API

## 2.1. Thiết kế Backend RESTful API bằng Node-RED

Flow trong `nodered/flows.json` sử dụng các node `http in` → `function` → `http response` cho 2 endpoint:

- `GET /api/diem`: Lọc sinh viên theo từ khóa (`q`), xếp loại (`xeploai`), sắp xếp (`sort=desc|asc`), chạy thuật toán tính điểm và thống kê toàn lớp.
- `POST /api/diem`: Kiểm tra hợp lệ đầu vào (điểm từ `0` đến `10`), cập nhật hoặc thêm mới sinh viên và trả về kết quả tức thì.

### Thuật toán xử lý dữ liệu quản lý điểm sinh viên

1. **Tính điểm tổng kết hệ 10:**
   $$\text{DiemTK} = \text{round}(0.1 \times \text{CC} + 0.3 \times \text{GK} + 0.6 \times \text{CK}, 2)$$
2. **Quy đổi điểm chữ, hệ 4 và xếp loại học lực:**
   - $\ge 9.0$: `A+` (4.0 — Xuất sắc)
   - $8.5 - 8.99$: `A` (4.0 — Giỏi); $8.0 - 8.49$: `B+` (3.5 — Giỏi)
   - $7.0 - 7.99$: `B` (3.0 — Khá)
   - $5.5 - 6.99$: `C` / `C+` (2.0–2.5 — Trung bình)
   - $4.0 - 5.49$: `D` / `D+` (1.0–1.5 — Trung bình yếu)
   - $< 4.0$: `F` (0.0 — Kém / Học lại)
3. **Thống kê lớp:** Tính tổng sinh viên, số lượng Đạt/Học lại, tỷ lệ Đạt (%), điểm trung bình chung cả lớp, điểm cao nhất và thủ khoa.

Đoạn mã xử lý chính trong node `function` của `GET /api/diem`:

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

**Minh chứng 7 — Giao diện Node-RED Flow (`GET /api/diem` và `POST /api/diem`):**

![Node-RED Flow API Quản lý điểm](images/07_nodered_flow.png)

---

## 2.2. Định tuyến API qua Nginx Reverse Proxy (Tránh CORS & Mixed Content)

Trong `nginx/default.conf`:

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

**Giải thích cơ chế bảo mật:**
- Khi trình duyệt tải Website 1 qua `https://web1.randomeveryday.id.vn` và JavaScript gọi `fetch("/api/diem")`, request đi tới **cùng giao thức HTTPS và cùng tên miền** (*Same-Origin*).
- **Tránh lỗi CORS:** Trình duyệt không chặn request vì Frontend và API dùng chung origin, không cần cấu hình `Access-Control-Allow-Origin` chéo cổng `:1880`.
- **Tránh lỗi Mixed Content:** Trình duyệt không cho phép trang `https://` gọi trực tiếp API `http://...:1880`. Nhờ Nginx nhận HTTPS từ Cloudflare Tunnel rồi chuyển tiếp nội bộ qua `http://nodered:1880`, mọi giao tiếp từ phía client đều được mã hóa HTTPS.

**Minh chứng 8 — Kết quả JSON trả về khi truy cập `https://web1.randomeveryday.id.vn/api/diem`:**

![Kết quả JSON từ API qua tên miền thật](images/08_api_json_response.png)

---

## 2.3. Tích hợp Frontend JavaScript (`fetch API`)

Trang `website1/index.html` sử dụng `fetch("/api/diem")` cho cả thao tác đọc/lọc danh sách (`GET`) và thêm/cập nhật điểm (`POST`), tự động tính toán lại bảng thống kê, hiển thị bảng điểm trực quan và in kèm JSON phản hồi thực tế.

Đoạn mã JavaScript tiêu biểu gọi API và hiển thị bảng dữ liệu (`website1/index.html`):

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

**Minh chứng 9 — Kết quả tích hợp Frontend JavaScript (`fetch API`) gọi `/api/diem` qua Nginx Reverse Proxy:**

![Kết quả tích hợp Frontend gọi API](images/09_frontend_api_result.jpg)

---

## 2.4. Tổng kết và bài học kinh nghiệm (Bài tập 2)

1. **Lỗi kỹ thuật gặp phải và cách khắc phục:**
   - **Lỗi `502 Bad Gateway` tạm thời lúc container vừa khởi động:** Khi toàn bộ stack vừa `up -d`, `btl_nginx` sẵn sàng trước `btl_nodered` khoảng 5–6 giây trong lúc Node-RED nạp `flows.json`, dẫn tới request API đầu tiên bị `Connection refused`. Khắc phục bằng cách chờ Node-RED khởi tạo xong (`Started flows`) trước khi gọi API và khai báo `depends_on: nodered` trong `docker-compose.yml`.
   - **Mất dữ liệu mặc định nếu gọi `POST /api/diem` trước `GET /api/diem`:** Khi Node-RED vừa khởi động lại, biến `global.get("dssv")` chưa được nạp; hàm xử lý `POST` ban đầu khởi tạo mảng rỗng làm thiếu 5 sinh viên mẫu. Khắc phục bằng cách bổ sung kiểm tra và nạp sẵn danh sách mặc định ở cả nhánh `POST`.
   - **Tránh lỗi `CORS` và `Mixed Content` khi chạy HTTPS:** Khi website chạy HTTPS qua Cloudflare Tunnel mà JavaScript gọi thẳng cổng `http://...:1880`, trình duyệt sẽ chặn ngay. Khắc phục triệt để bằng cách cấu hình `location /api/` với `proxy_pass http://nodered:1880/api/;` trên Nginx và gọi đường dẫn tương đối `/api/diem` từ Frontend.
2. **Kiến thức rút ra:**
   - Hiểu cách xây dựng RESTful API bằng Node-RED (`http in`, `function`, `http response`) và tách biệt xử lý thuật toán ở Backend với phần hiển thị ở Frontend.
   - Hiểu rõ vai trò của Reverse Proxy trong việc bảo mật giao tiếp, thống nhất điểm truy cập (Single Entry Point) và giải quyết triệt để vấn đề CORS / Mixed Content.
