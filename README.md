# filmproduction

# Film Production Dashboard

A containerized, full-stack Kanban scheduling system built to manage a 70-day film production schedule in New York (August 26 – December 16, 2026). 

The provided setup script automatically scaffolds the entire application stack—including a React/Vite frontend, a Flask + Socket.IO backend, PostgreSQL database, Redis cache, and an Nginx reverse proxy—along with lifecycle management scripts.

---

## 🏗️ Architecture & Tech Stack

| Layer | Technology | Container Name | Internal Port |
| :--- | :--- | :--- | :--- |
| **Reverse Proxy** | Nginx (Alpine) | `film-nginx` | `80` (Exposed) |
| **Frontend** | React 18, Vite, React DnD, Axios | `film-frontend` | `80` (Mapped to `3000`) |
| **Backend API** | Python 3.9, Flask, Flask-SocketIO, Eventlet | `film-backend` | `5001` (Mapped to `5001`) |
| **Database** | PostgreSQL 15 (Alpine) | `film-db` | `5432` |
| **Cache / PubSub** | Redis 7 (Alpine) | `film-redis` | `6379` |

---

## 📋 Prerequisites

Ensure the following tools are installed on your host machine before running the setup script:
* **Bash** (Linux/macOS or WSL2 on Windows)
* **Docker** (Engine 20.10+)
* **Docker Compose** (v1.29+ or Docker Compose V2 plugin)
* **OpenSSL** (used during scaffolding to generate secure random secrets)

---

## 🚀 Installation & Setup

### 1. Scaffold the Project
Save the generator script (e.g., as `setup.sh`), make it executable, and run it:

```bash
chmod +x setup.sh
./setup.sh

```

* When prompted, enter a directory name for your project (defaults to `film-production`).
* The script generates all source code, Dockerfiles, database schemas, environment variables (`.env`), and helper scripts inside that folder.

### 2. Build and Deploy

Navigate into your newly created project directory and run the generated installer:

```bash
cd film-production
./install.sh

```

This script verifies your Docker installation, builds the frontend and backend images, launches all 5 containers in detached mode, and runs health checks after a 30-second initialization window.

---

## 🌐 Access & Default Credentials

Once the containers are healthy, access the platform via your browser:

* **Dashboard UI:** `http://localhost` (or `http://localhost:3000` directly)
* **Backend API Health:** `http://localhost/api/health` (or `http://localhost:5001/health`)

### Default Producer Login

* **Email:** `producer@film.com`
* **Password:** `producer123`

---

## ✨ Key Features

* **70-Day Shooting Timeline:** Automatically initializes a sequential 70-day calendar starting `2026-08-26` through `2026-12-16` in New York.
* **Drag-and-Drop Kanban Scheduling:** Drag production elements from categorized sidebar boards directly onto specific shooting days.
* **Categorized Production Boards:**
* 🎥 **Equipment & Gear:** Pre-loaded with cinema cameras (Arri Alexa Mini LF), grip gear (Cherry Picker, Dolly), lighting (HMI 1200W), and sound kits, complete with daily rental rates and quantities.
* 🎭 **Cast (DOOD):** Track cast availability and Days Out Of Days.
* 👥 **Crew (DOOD):** Schedule key crew roles (Director, DP, 1st AD).
* 📋 **Documents & Permits:** Manage NYC filming permits, location agreements, and insurance certificates.
* 📜 **Script & Call Sheets:** Organize script drafts, shot lists, and daily call sheets.


* **Real-Time Synchronization:** Uses WebSockets (`Socket.IO`) to broadcast board updates immediately across connected clients.

---

## 📁 Generated Directory Structure

```text
<project-name>/
├── backend/
│   ├── src/
│   │   └── app.py             # Flask API, JWT auth, Socket.IO & DB seeding
│   ├── Dockerfile
│   └── requirements.txt
├── frontend/
│   ├── src/
│   │   ├── App.jsx            # React Router, DnD Dashboard & Login views
│   │   ├── App.css            # Dark-mode responsive styling
│   │   └── main.jsx
│   ├── Dockerfile
│   ├── nginx.conf             # Frontend SPA routing & proxy rules
│   ├── package.json
│   └── vite.config.js
├── nginx/
│   └── nginx.conf             # Root reverse proxy (/ and /api/)
├── shared/
│   └── init.sql               # PostgreSQL schema, indexes & default seed data
├── data/                      # Persistent bind-mounted volumes
│   ├── postgres/
│   ├── redis/
│   └── uploads/
├── .env                       # Auto-generated secrets & production dates
├── docker-compose.yml         # Multi-container orchestration
├── install.sh                 # Full build, boot & health-check script
├── start.sh                   # Quick start script
├── stop.sh                    # Graceful shutdown script
└── README.md                  # Auto-generated project reference

```

---

## 🛠️ Management & Operations

Use the generated helper scripts inside the project folder or standard Docker Compose commands:

```bash
# Start containers in the background
./start.sh

# Stop and remove containers (preserves ./data volumes)
./stop.sh

# Tail logs for all services or a specific container
docker-compose logs -f
docker-compose logs -f backend

# Restart a single service
docker-compose restart frontend

```

---

## 🗄️ Database Schema Overview

On initial startup, `shared/init.sql` creates the `filmproduction` database with UUID support and the following core tables:

* `users`: Role-based accounts (`producer`, `director`, `assistant_director`, `production_manager`).
* `projects`: High-level production metadata and date boundaries.
* `shooting_days`: Individual shoot days (`day_number` 1–70), dates, scenes, and statuses.
* `kanban_boards` & `kanban_items`: Categorized resource pools and items assigned to specific shooting days.
* `equipment_items`: Inventory catalog with `daily_cost` and `quantity_available`.
* `team_members`: Cast and crew rosters, rates, and contract dates.
* `documents`: Metadata and file paths for uploaded permits, contracts, and call sheets.

---

## 🔒 Security & Production Notes

* **Secrets Generation:** Running the setup script automatically populates `.env` with cryptographically random passwords and keys via `openssl rand -hex`.
* **Production Hardening:** Before exposing this stack to the public internet:
1. Set `DEBUG=false` in `.env`.
2. Replace the default `producer@film.com` password hash in PostgreSQL.
3. Configure TLS/HTTPS termination in `nginx/nginx.conf`.
4. Restrict `CORS` and `SocketIO` `cors_allowed_origins` in `backend/src/app.py` to your domain.



```

```
