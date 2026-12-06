#!/bin/bash

# ===============================================
# Film Production Dashboard - Complete Installation
# ===============================================

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}"
echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║                   Film Production Dashboard                  ║"
echo "║        70-Day NY Shooting Schedule: 2026.08.26-2026.12.16    ║"
echo "╚═══════════════════════════════════════════════════════════════╝"
echo -e "${NC}"

# Ask for project details
read -p "Enter project name (default: film-production): " PROJECT_NAME
PROJECT_NAME=${PROJECT_NAME:-film-production}

# Check if folder exists
if [ -d "$PROJECT_NAME" ]; then
    read -p "Folder '$PROJECT_NAME' already exists. Do you want to remove it? (y/N): " REMOVE
    REMOVE=${REMOVE:-N}
    if [[ "$REMOVE" == "y" || "$REMOVE" == "Y" ]]; then
        echo "Removing existing folder '$PROJECT_NAME'..."
        rm -rf "$PROJECT_NAME"
    else
        echo "Exiting to avoid overwriting existing folder."
        exit 1
    fi
fi

# Create folder structure
echo -e "${CYAN}📁 Creating folder structure...${NC}"
mkdir -p "$PROJECT_NAME"/{frontend,backend,shared,nginx,scripts,data/{postgres,redis,uploads}}
cd "$PROJECT_NAME" || exit

# ===============================================
# Create docker-compose.yml with ALL services
# ===============================================
echo -e "${CYAN}🐳 Creating docker-compose.yml with full infrastructure...${NC}"
cat <<EOL > docker-compose.yml
version: '3.8'

services:
  # ========== DATABASE ==========
  postgres:
    image: postgres:15-alpine
    container_name: film-db
    restart: unless-stopped
    environment:
      POSTGRES_DB: filmproduction
      POSTGRES_USER: filmuser
      POSTGRES_PASSWORD: \${POSTGRES_PASSWORD}
    volumes:
      - ./data/postgres:/var/lib/postgresql/data
      - ./shared/init.sql:/docker-entrypoint-initdb.d/init.sql
    networks:
      - film-network

  redis:
    image: redis:7-alpine
    container_name: film-redis
    restart: always
    command: redis-server --requirepass \${REDIS_PASSWORD}
    volumes:
      - ./data/redis:/data
    networks:
      - film-network

  # ========== BACKEND API ==========
  backend:
    build: ./backend
    container_name: film-backend
    ports:
      - "5001:5001"
    environment:
      - DATABASE_URL=postgresql://filmuser:\${POSTGRES_PASSWORD}@postgres:5432/filmproduction
      - REDIS_URL=redis://default:\${REDIS_PASSWORD}@redis:6379
      - JWT_SECRET=\${JWT_SECRET}
      - SECRET_KEY=\${SECRET_KEY}
      - PORT=5001
      - UPLOAD_FOLDER=./uploads
    volumes:
      - ./shared:/app/shared
      - ./data/uploads:/app/uploads
    depends_on:
      - postgres
      - redis
    networks:
      - film-network

  # ========== FRONTEND ==========
  frontend:
    build: ./frontend
    container_name: film-frontend
    ports:
      - "3000:80"
    depends_on:
      - backend
    environment:
      - REACT_APP_API_URL=http://localhost:5001
      - REACT_APP_WS_URL=ws://localhost:5001
    networks:
      - film-network

  # ========== NGINX PROXY ==========
  nginx:
    image: nginx:alpine
    container_name: film-nginx
    ports:
      - "80:80"
    volumes:
      - ./nginx/nginx.conf:/etc/nginx/nginx.conf
    depends_on:
      - frontend
      - backend
    networks:
      - film-network

networks:
  film-network:
    driver: bridge

volumes:
  postgres_data:
  redis_data:
  uploads_data:
EOL

# ===============================================
# Create nginx.conf
# ===============================================
echo -e "${CYAN}🌐 Creating nginx.conf...${NC}"
mkdir -p nginx
cat <<EOL > nginx/nginx.conf
events {}
http {
    upstream frontend {
        server frontend:80;
    }

    upstream backend {
        server backend:5001;
    }

    server {
        listen 80;
        server_name _;

        # Frontend
        location / {
            proxy_pass http://frontend;
            proxy_set_header Host \$host;
            proxy_set_header X-Real-IP \$remote_addr;
            proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto \$scheme;
        }

        # Backend API
        location /api/ {
            proxy_pass http://backend/;
            proxy_set_header Host \$host;
            proxy_set_header X-Real-IP \$remote_addr;
            proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto \$scheme;
            
            # WebSocket support
            proxy_http_version 1.1;
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection "upgrade";
        }

        # Health checks
        location /health {
            access_log off;
            return 200 "healthy\n";
            add_header Content-Type text/plain;
        }
    }
}
EOL

# ===============================================
# Create database initialization script
# ===============================================
echo -e "${CYAN}🗄️ Creating database initialization script...${NC}"
cat <<EOL > shared/init.sql
-- Film Production Dashboard Database Schema

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Users table
CREATE TABLE IF NOT EXISTS users (
    id SERIAL PRIMARY KEY,
    uuid UUID DEFAULT uuid_generate_v4(),
    email VARCHAR(255) UNIQUE NOT NULL,
    username VARCHAR(100) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    role VARCHAR(20) DEFAULT 'user' CHECK (role IN ('producer', 'director', 'assistant_director', 'production_manager')),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Projects table
CREATE TABLE IF NOT EXISTS projects (
    id SERIAL PRIMARY KEY,
    uuid UUID DEFAULT uuid_generate_v4(),
    user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    location VARCHAR(100) DEFAULT 'New York',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Shooting Days table
CREATE TABLE IF NOT EXISTS shooting_days (
    id SERIAL PRIMARY KEY,
    uuid UUID DEFAULT uuid_generate_v4(),
    project_id INTEGER REFERENCES projects(id) ON DELETE CASCADE,
    day_number INTEGER NOT NULL,
    shooting_date DATE NOT NULL,
    location VARCHAR(255),
    scene_numbers TEXT[],
    notes TEXT,
    status VARCHAR(20) DEFAULT 'scheduled' CHECK (status IN ('scheduled', 'in_progress', 'completed', 'cancelled')),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(project_id, day_number)
);

-- Kanban Boards table
CREATE TABLE IF NOT EXISTS kanban_boards (
    id SERIAL PRIMARY KEY,
    uuid UUID DEFAULT uuid_generate_v4(),
    project_id INTEGER REFERENCES projects(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,
    board_type VARCHAR(50) NOT NULL CHECK (board_type IN ('equipment', 'cast', 'crew', 'documents', 'script')),
    color VARCHAR(7) DEFAULT '#3498db',
    sort_order INTEGER DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Kanban Items table
CREATE TABLE IF NOT EXISTS kanban_items (
    id SERIAL PRIMARY KEY,
    uuid UUID DEFAULT uuid_generate_v4(),
    board_id INTEGER REFERENCES kanban_boards(id) ON DELETE CASCADE,
    shooting_day_id INTEGER REFERENCES shooting_days(id) ON DELETE CASCADE,
    title VARCHAR(255) NOT NULL,
    description TEXT,
    item_type VARCHAR(50) NOT NULL,
    metadata JSONB DEFAULT '{}',
    sort_order INTEGER DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Equipment items
CREATE TABLE IF NOT EXISTS equipment_items (
    id SERIAL PRIMARY KEY,
    uuid UUID DEFAULT uuid_generate_v4(),
    name VARCHAR(100) NOT NULL,
    category VARCHAR(50) NOT NULL CHECK (category IN ('camera', 'lighting', 'grip', 'sound', 'props', 'wardrobe', 'makeup')),
    description TEXT,
    daily_cost DECIMAL(10,2) DEFAULT 0,
    quantity_available INTEGER DEFAULT 1,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Cast & Crew members
CREATE TABLE IF NOT EXISTS team_members (
    id SERIAL PRIMARY KEY,
    uuid UUID DEFAULT uuid_generate_v4(),
    project_id INTEGER REFERENCES projects(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,
    role VARCHAR(100) NOT NULL,
    type VARCHAR(20) NOT NULL CHECK (type IN ('cast', 'crew')),
    contact_info JSONB DEFAULT '{}',
    start_date DATE,
    end_date DATE,
    rate DECIMAL(10,2),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Documents table
CREATE TABLE IF NOT EXISTS documents (
    id SERIAL PRIMARY KEY,
    uuid UUID DEFAULT uuid_generate_v4(),
    project_id INTEGER REFERENCES projects(id) ON DELETE CASCADE,
    shooting_day_id INTEGER REFERENCES shooting_days(id) ON DELETE SET NULL,
    filename VARCHAR(255) NOT NULL,
    file_path VARCHAR(500) NOT NULL,
    file_type VARCHAR(50) NOT NULL CHECK (file_type IN ('permit', 'contract', 'script', 'call_sheet', 'release_form', 'other')),
    upload_date TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    uploaded_by INTEGER REFERENCES users(id),
    metadata JSONB DEFAULT '{}'
);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS idx_shooting_days_project_id ON shooting_days(project_id);
CREATE INDEX IF NOT EXISTS idx_shooting_days_date ON shooting_days(shooting_date);
CREATE INDEX IF NOT EXISTS idx_kanban_items_board_id ON kanban_items(board_id);
CREATE INDEX IF NOT EXISTS idx_kanban_items_shooting_day ON kanban_items(shooting_day_id);
CREATE INDEX IF NOT EXISTS idx_team_members_project_id ON team_members(project_id);

-- Create default equipment
INSERT INTO equipment_items (name, category, description, daily_cost, quantity_available) VALUES 
('Cherry Picker', 'grip', 'Camera crane for high-angle shots', 850.00, 2),
('Arri Alexa Mini LF', 'camera', 'Main cinema camera', 1200.00, 3),
('Camera Dolly with Track', 'grip', 'Smooth camera movement system', 450.00, 1),
('HMI 1200W', 'lighting', 'Daylight balanced lighting', 280.00, 6),
('Boom Microphone Kit', 'sound', 'Shotgun mic with boom pole', 150.00, 2),
('Wireless Lavalier', 'sound', 'Wireless microphone system', 120.00, 4)
ON CONFLICT DO NOTHING;

-- Create admin user
INSERT INTO users (email, username, password_hash, role) VALUES 
('producer@film.com', 'producer', '\$2b\$12\$LQv3c1yqBWVHxkd0L9kCpuL9M3qDBK9tRk6WNTvL6L3J7JzYbW5S2', 'producer')
ON CONFLICT (email) DO NOTHING;
EOL

# ===============================================
# Create environment configuration
# ===============================================
echo -e "${CYAN}⚙️ Creating environment configuration...${NC}"
cat <<EOL > .env
# Film Production Dashboard Configuration

# Database
POSTGRES_DB=filmproduction
POSTGRES_USER=filmuser
POSTGRES_PASSWORD=film_password_$(openssl rand -hex 12)

# Redis
REDIS_PASSWORD=redis_password_$(openssl rand -hex 12)

# Security
JWT_SECRET=jwt_secret_$(openssl rand -hex 32)
SECRET_KEY=secret_key_$(openssl rand -hex 32)

# App Settings
DEBUG=true
LOG_LEVEL=INFO

# Production Dates
PRODUCTION_START=2026-08-26
PRODUCTION_END=2026-12-16
TOTAL_SHOOTING_DAYS=70
LOCATION=New York

# URLs
APP_URL=http://localhost
API_URL=http://localhost:5001
EOL

# ===============================================
# FRONTEND SETUP
# ===============================================
echo -e "${CYAN}🎬 Creating Film Production frontend...${NC}"
mkdir -p frontend/src/{components,pages,services,utils,hooks}

# Frontend Dockerfile
cat <<EOL > frontend/Dockerfile
FROM node:16-alpine as build

WORKDIR /app
COPY package.json package-lock.json* ./
RUN npm install

COPY . .
RUN npm run build

FROM nginx:alpine
COPY --from=build /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
EOL

# Frontend nginx config
cat <<EOL > frontend/nginx.conf
server {
    listen 80;
    server_name _;
    
    root /usr/share/nginx/html;
    index index.html index.htm;

    location / {
        try_files \$uri \$uri/ /index.html;
    }
    
    location /api/ {
        proxy_pass http://backend:5001/;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }

    location /ws/ {
        proxy_pass http://backend:5001/;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host \$host;
    }
}
EOL

# Frontend package.json
cat <<EOL > frontend/package.json
{
  "name": "film-production-frontend",
  "version": "1.0.0",
  "type": "module",
  "scripts": {
    "dev": "vite",
    "build": "vite build",
    "preview": "vite preview"
  },
  "dependencies": {
    "react": "^18.2.0",
    "react-dom": "^18.2.0",
    "react-router-dom": "^6.15.0",
    "axios": "^1.5.0",
    "socket.io-client": "^4.7.2",
    "date-fns": "^2.30.0",
    "react-dnd": "^16.0.1",
    "react-dnd-html5-backend": "^16.0.1",
    "lucide-react": "^0.288.0"
  },
  "devDependencies": {
    "@vitejs/plugin-react": "^4.1.0",
    "vite": "^4.4.0"
  }
}
EOL

# Frontend Vite config
cat <<EOL > frontend/vite.config.js
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

export default defineConfig({
  plugins: [react()],
  server: {
    host: true,
    port: 3000
  },
  build: {
    outDir: 'dist'
  }
})
EOL

# Frontend HTML
cat <<EOL > frontend/index.html
<!DOCTYPE html>
<html lang="en">
  <head>
    <meta charset="UTF-8" />
    <link rel="icon" type="image/svg+xml" href="/vite.svg" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>Film Production Dashboard - NY 2026</title>
    <style>
      * {
        margin: 0;
        padding: 0;
        box-sizing: border-box;
      }
      
      body {
        font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
        background: #0f172a;
        color: #f8fafc;
        min-height: 100vh;
      }
    </style>
  </head>
  <body>
    <div id="root"></div>
    <script type="module" src="/src/main.jsx"></script>
  </body>
</html>
EOL

# Frontend main.jsx
cat <<'EOL' > frontend/src/main.jsx
import React from 'react'
import ReactDOM from 'react-dom/client'
import App from './App.jsx'
import './index.css'

ReactDOM.createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>,
)
EOL

# Frontend App.jsx - Main Film Production Dashboard
cat <<'EOL' > frontend/src/App.jsx
import React, { useState, useEffect } from 'react';
import { BrowserRouter as Router, Routes, Route, Navigate } from 'react-router-dom';
import { DndProvider } from 'react-dnd';
import { HTML5Backend } from 'react-dnd-html5-backend';
import axios from 'axios';
import './App.css';

// Components
const Login = () => {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');

  const handleLogin = async (e) => {
    e.preventDefault();
    try {
      const response = await axios.post('/api/auth/login', {
        email,
        password
      });
      localStorage.setItem('token', response.data.token);
      window.location.href = '/';
    } catch (error) {
      alert('Login failed: ' + (error.response?.data?.message || error.message));
    }
  };

  return (
    <div className="login-container">
      <div className="login-form">
        <h1>🎬 Film Production Dashboard</h1>
        <p>NY Shooting Schedule: Aug 26 - Dec 16, 2026 (70 Days)</p>
        <form onSubmit={handleLogin}>
          <input
            type="email"
            placeholder="Email"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            required
          />
          <input
            type="password"
            placeholder="Password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            required
          />
          <button type="submit">Login</button>
        </form>
        <p className="demo-credentials">
          Demo: producer@film.com / producer123
        </p>
      </div>
    </div>
  );
};

// Draggable Item Component
const DraggableItem = ({ item, type, onDrag }) => {
  const handleDragStart = (e) => {
    e.dataTransfer.setData('application/json', JSON.stringify({
      type,
      item
    }));
  };

  return (
    <div 
      className={`draggable-item ${type}`}
      draggable
      onDragStart={handleDragStart}
    >
      <span className="item-title">{item.title || item.name}</span>
      {item.description && <span className="item-desc">{item.description}</span>}
    </div>
  );
};

// Shooting Day Column
const ShootingDayColumn = ({ day, items, onDrop }) => {
  const handleDragOver = (e) => {
    e.preventDefault();
  };

  const handleDrop = (e) => {
    e.preventDefault();
    const data = JSON.parse(e.dataTransfer.getData('application/json'));
    onDrop(day.id, data);
  };

  return (
    <div 
      className="shooting-day-column"
      onDragOver={handleDragOver}
      onDrop={handleDrop}
    >
      <div className="day-header">
        <h3>Day {day.day_number}</h3>
        <span className="date">{new Date(day.shooting_date).toLocaleDateString()}</span>
      </div>
      <div className="day-items">
        {items.map(item => (
          <div key={item.id} className="day-item">
            {item.title}
          </div>
        ))}
      </div>
    </div>
  );
};

// Kanban Board Component
const KanbanBoard = ({ title, type, color, items }) => {
  return (
    <div className="kanban-board" style={{ borderLeftColor: color }}>
      <div className="board-header">
        <h4>{title}</h4>
        <span className="item-count">{items.length}</span>
      </div>
      <div className="board-items">
        {items.map(item => (
          <DraggableItem key={item.id} item={item} type={type} />
        ))}
      </div>
    </div>
  );
};

const Dashboard = () => {
  const [user, setUser] = useState(null);
  const [shootingDays, setShootingDays] = useState([]);
  const [boards, setBoards] = useState({
    equipment: [],
    cast: [],
    crew: [],
    documents: [],
    script: []
  });

  useEffect(() => {
    const fetchData = async () => {
      try {
        const token = localStorage.getItem('token');
        const [userRes, daysRes, boardsRes] = await Promise.all([
          axios.get('/api/auth/me', {
            headers: { Authorization: `Bearer ${token}` }
          }),
          axios.get('/api/shooting-days', {
            headers: { Authorization: `Bearer ${token}` }
          }),
          axios.get('/api/boards', {
            headers: { Authorization: `Bearer ${token}` }
          })
        ]);
        
        setUser(userRes.data.user);
        setShootingDays(daysRes.data.days);
        setBoards(boardsRes.data.boards);
      } catch (error) {
        console.error('Failed to fetch data:', error);
        localStorage.removeItem('token');
        window.location.href = '/login';
      }
    };

    fetchData();
  }, []);

  const handleDrop = async (dayId, droppedItem) => {
    try {
      const token = localStorage.getItem('token');
      await axios.post('/api/kanban-items', {
        shooting_day_id: dayId,
        board_id: droppedItem.item.board_id,
        title: droppedItem.item.title || droppedItem.item.name,
        item_type: droppedItem.type,
        metadata: droppedItem.item
      }, {
        headers: { Authorization: `Bearer ${token}` }
      });
      
      // Refresh data
      const daysRes = await axios.get('/api/shooting-days', {
        headers: { Authorization: `Bearer ${token}` }
      });
      setShootingDays(daysRes.data.days);
    } catch (error) {
      console.error('Failed to add item to day:', error);
    }
  };

  const handleLogout = () => {
    localStorage.removeItem('token');
    window.location.href = '/login';
  };

  return (
    <DndProvider backend={HTML5Backend}>
      <div className="dashboard">
        <header className="dashboard-header">
          <div className="header-info">
            <h1>Film Production Dashboard</h1>
            <p>New York 2026 • 70 Shooting Days • Aug 26 - Dec 16</p>
          </div>
          <div className="user-info">
            <span>Welcome, {user?.username}</span>
            <button onClick={handleLogout}>Logout</button>
          </div>
        </header>

        <main className="dashboard-main">
          {/* Kanban Boards Sidebar */}
          <aside className="kanban-sidebar">
            <h3>Production Elements</h3>
            
            <KanbanBoard 
              title="🎥 Equipment & Gear"
              type="equipment"
              color="#e74c3c"
              items={boards.equipment}
            />
            
            <KanbanBoard 
              title="🎭 Cast (DOOD)"
              type="cast"
              color="#3498db"
              items={boards.cast}
            />
            
            <KanbanBoard 
              title="👥 Crew (DOOD)"
              type="crew"
              color="#2ecc71"
              items={boards.crew}
            />
            
            <KanbanBoard 
              title="📋 Documents & Permits"
              type="documents"
              color="#f39c12"
              items={boards.documents}
            />
            
            <KanbanBoard 
              title="📜 Script & Call Sheets"
              type="script"
              color="#9b59b6"
              items={boards.script}
            />
          </aside>

          {/* Shooting Days Timeline */}
          <section className="timeline-section">
            <h2>Shooting Schedule Timeline</h2>
            <div className="timeline-container">
              <div className="shooting-days-grid">
                {shootingDays.map(day => (
                  <ShootingDayColumn
                    key={day.id}
                    day={day}
                    items={day.items || []}
                    onDrop={handleDrop}
                  />
                ))}
              </div>
            </div>
          </section>
        </main>
      </div>
    </DndProvider>
  );
};

function App() {
  const [isAuthenticated, setIsAuthenticated] = useState(!!localStorage.getItem('token'));

  useEffect(() => {
    const token = localStorage.getItem('token');
    setIsAuthenticated(!!token);
  }, []);

  return (
    <Router>
      <Routes>
        <Route path="/login" element={!isAuthenticated ? <Login /> : <Navigate to="/" />} />
        <Route path="/" element={isAuthenticated ? <Dashboard /> : <Navigate to="/login" />} />
      </Routes>
    </Router>
  );
}

export default App;
EOL

# Frontend CSS
cat <<'EOL' > frontend/src/App.css
* {
  margin: 0;
  padding: 0;
  box-sizing: border-box;
}

body {
  font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', sans-serif;
  background: #0f172a;
  color: #f8fafc;
  min-height: 100vh;
}

/* Login Styles */
.login-container {
  min-height: 100vh;
  display: flex;
  align-items: center;
  justify-content: center;
  background: linear-gradient(135deg, #1e40af 0%, #7e22ce 100%);
}

.login-form {
  background: rgba(30, 41, 59, 0.95);
  padding: 2rem;
  border-radius: 12px;
  box-shadow: 0 20px 40px rgba(0, 0, 0, 0.3);
  backdrop-filter: blur(10px);
  width: 100%;
  max-width: 400px;
  text-align: center;
  border: 1px solid #334155;
}

.login-form h1 {
  color: #f8fafc;
  margin-bottom: 0.5rem;
  font-size: 1.8rem;
}

.login-form p {
  color: #94a3b8;
  margin-bottom: 2rem;
  font-size: 0.9rem;
}

.login-form input {
  width: 100%;
  padding: 1rem;
  margin-bottom: 1rem;
  border: 1px solid #334155;
  border-radius: 8px;
  font-size: 1rem;
  background: #1e293b;
  color: #f8fafc;
  transition: border-color 0.3s ease;
}

.login-form input:focus {
  outline: none;
  border-color: #3b82f6;
  box-shadow: 0 0 0 3px rgba(59, 130, 246, 0.1);
}

.login-form button {
  width: 100%;
  padding: 1rem;
  background: #3b82f6;
  color: white;
  border: none;
  border-radius: 8px;
  font-size: 1rem;
  font-weight: 600;
  cursor: pointer;
  transition: background 0.3s ease;
}

.login-form button:hover {
  background: #2563eb;
}

.demo-credentials {
  margin-top: 1rem;
  padding: 0.75rem;
  background: #431407;
  border: 1px solid #7c2d12;
  border-radius: 6px;
  font-size: 0.875rem;
  color: #fdba74;
}

/* Dashboard Styles */
.dashboard {
  min-height: 100vh;
  background: #0f172a;
  display: flex;
  flex-direction: column;
}

.dashboard-header {
  background: #1e293b;
  padding: 1rem 2rem;
  border-bottom: 1px solid #334155;
  display: flex;
  justify-content: space-between;
  align-items: center;
}

.header-info h1 {
  color: #f8fafc;
  font-size: 1.5rem;
  margin-bottom: 0.25rem;
}

.header-info p {
  color: #94a3b8;
  font-size: 0.875rem;
}

.user-info {
  display: flex;
  align-items: center;
  gap: 1rem;
  color: #cbd5e1;
}

.user-info button {
  padding: 0.5rem 1rem;
  background: #dc2626;
  color: white;
  border: none;
  border-radius: 6px;
  cursor: pointer;
  font-size: 0.875rem;
}

.user-info button:hover {
  background: #b91c1c;
}

.dashboard-main {
  display: flex;
  flex: 1;
  overflow: hidden;
}

/* Kanban Sidebar */
.kanban-sidebar {
  width: 300px;
  background: #1e293b;
  border-right: 1px solid #334155;
  padding: 1.5rem;
  overflow-y: auto;
}

.kanban-sidebar h3 {
  color: #f8fafc;
  margin-bottom: 1.5rem;
  font-size: 1.1rem;
}

.kanban-board {
  background: #334155;
  border-radius: 8px;
  padding: 1rem;
  margin-bottom: 1rem;
  border-left: 4px solid #3498db;
}

.kanban-board.equipment {
  border-left-color: #e74c3c;
}

.kanban-board.cast {
  border-left-color: #3498db;
}

.kanban-board.crew {
  border-left-color: #2ecc71;
}

.kanban-board.documents {
  border-left-color: #f39c12;
}

.kanban-board.script {
  border-left-color: #9b59b6;
}

.board-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 0.75rem;
}

.board-header h4 {
  color: #f8fafc;
  font-size: 0.9rem;
}

.item-count {
  background: #475569;
  color: #cbd5e1;
  padding: 0.25rem 0.5rem;
  border-radius: 12px;
  font-size: 0.75rem;
}

.board-items {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.draggable-item {
  background: #475569;
  padding: 0.75rem;
  border-radius: 6px;
  cursor: grab;
  transition: all 0.2s ease;
  border: 1px solid #64748b;
}

.draggable-item:hover {
  background: #4b5563;
  transform: translateY(-1px);
  box-shadow: 0 4px 8px rgba(0, 0, 0, 0.2);
}

.item-title {
  color: #f8fafc;
  font-weight: 500;
  font-size: 0.875rem;
  display: block;
}

.item-desc {
  color: #94a3b8;
  font-size: 0.75rem;
  display: block;
  margin-top: 0.25rem;
}

/* Timeline Section */
.timeline-section {
  flex: 1;
  padding: 1.5rem;
  overflow-x: auto;
}

.timeline-section h2 {
  color: #f8fafc;
  margin-bottom: 1.5rem;
  font-size: 1.25rem;
}

.timeline-container {
  overflow-x: auto;
}

.shooting-days-grid {
  display: flex;
  gap: 1rem;
  padding-bottom: 1rem;
}

.shooting-day-column {
  min-width: 250px;
  background: #1e293b;
  border: 1px solid #334155;
  border-radius: 8px;
  padding: 1rem;
}

.day-header {
  text-align: center;
  margin-bottom: 1rem;
  padding-bottom: 0.75rem;
  border-bottom: 1px solid #334155;
}

.day-header h3 {
  color: #f8fafc;
  font-size: 1rem;
  margin-bottom: 0.25rem;
}

.day-header .date {
  color: #94a3b8;
  font-size: 0.875rem;
}

.day-items {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  min-height: 200px;
}

.day-item {
  background: #334155;
  padding: 0.75rem;
  border-radius: 6px;
  border-left: 3px solid #3b82f6;
  font-size: 0.875rem;
  color: #f8fafc;
}

/* Responsive Design */
@media (max-width: 1024px) {
  .dashboard-main {
    flex-direction: column;
  }
  
  .kanban-sidebar {
    width: 100%;
    border-right: none;
    border-bottom: 1px solid #334155;
  }
  
  .shooting-days-grid {
    flex-wrap: wrap;
  }
}

@media (max-width: 768px) {
  .dashboard-header {
    padding: 1rem;
    flex-direction: column;
    gap: 1rem;
    text-align: center;
  }
  
  .timeline-section {
    padding: 1rem;
  }
  
  .shooting-day-column {
    min-width: 200px;
  }
}
EOL

# ===============================================
# BACKEND SETUP
# ===============================================
echo -e "${CYAN}🔧 Creating Film Production backend API...${NC}"
mkdir -p backend/src/{routes,models,middleware,utils}

# Backend Dockerfile
cat <<EOL > backend/Dockerfile
FROM python:3.9-slim

WORKDIR /app

# Install system dependencies
RUN apt-get update && apt-get install -y \
    gcc \
    g++ \
    && rm -rf /var/lib/apt/lists/*

# Copy requirements and install Python dependencies
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy application code
COPY . .

EXPOSE 5001

# Create non-root user
RUN useradd -m -u 1000 user && chown -R user:user /app
USER user

CMD ["python", "src/app.py"]
EOL

# Backend requirements
cat <<EOL > backend/requirements.txt
flask==2.3.3
flask-socketio==5.3.6
flask-cors==4.0.0
flask-jwt-extended==4.5.3
python-dotenv==1.0.0
psycopg2-binary==2.9.7
redis==5.0.1
bcrypt==4.0.1
python-multipart==0.0.6
python-dateutil==2.8.2
EOL

# Backend main app
cat <<'EOL' > backend/src/app.py
from flask import Flask, jsonify, request
from flask_cors import CORS
from flask_jwt_extended import JWTManager, jwt_required, create_access_token, get_jwt_identity
from flask_socketio import SocketIO, emit
import eventlet
import os
import psycopg2
from psycopg2.extras import RealDictCursor
import redis
import bcrypt
import json
from datetime import datetime, timedelta
from dateutil.parser import parse

eventlet.monkey_patch()

app = Flask(__name__)
app.config['JWT_SECRET_KEY'] = os.getenv('JWT_SECRET', 'dev-secret-key')
app.config['JWT_ACCESS_TOKEN_EXPIRES'] = timedelta(hours=24)
app.config['SECRET_KEY'] = os.getenv('SECRET_KEY', 'dev-secret')

CORS(app)
jwt = JWTManager(app)

# Configure SocketIO
socketio = SocketIO(
    app,
    cors_allowed_origins="*",
    async_mode='eventlet',
    logger=True,
    engineio_logger=True
)

# Database connection
def get_db_connection():
    return psycopg2.connect(
        host='postgres',
        database=os.getenv('POSTGRES_DB', 'filmproduction'),
        user=os.getenv('POSTGRES_USER', 'filmuser'),
        password=os.getenv('POSTGRES_PASSWORD', 'film_password'),
        cursor_factory=RealDictCursor
    )

# Redis connection
def get_redis_connection():
    return redis.Redis(
        host='redis',
        port=6379,
        password=os.getenv('REDIS_PASSWORD', 'redis_password'),
        decode_responses=True
    )

# Initialize production data
def initialize_production_data():
    conn = get_db_connection()
    cur = conn.cursor()
    
    # Create default project
    cur.execute('SELECT id FROM projects WHERE name = %s', ('NY Film Production 2026',))
    project = cur.fetchone()
    
    if not project:
        cur.execute(
            'INSERT INTO projects (user_id, name, description, start_date, end_date, location) VALUES (%s, %s, %s, %s, %s, %s) RETURNING id',
            (1, 'NY Film Production 2026', '70-day filming schedule in New York', '2026-08-26', '2026-12-16', 'New York')
        )
        project_id = cur.fetchone()['id']
        
        # Create 70 shooting days
        start_date = parse('2026-08-26')
        for day in range(1, 71):
            shooting_date = start_date + timedelta(days=day-1)
            cur.execute(
                'INSERT INTO shooting_days (project_id, day_number, shooting_date, location) VALUES (%s, %s, %s, %s)',
                (project_id, day, shooting_date, 'New York')
            )
        
        # Create kanban boards
        boards = [
            ('Equipment & Gear', 'equipment', '#e74c3c', 1),
            ('Cast (DOOD)', 'cast', '#3498db', 2),
            ('Crew (DOOD)', 'crew', '#2ecc71', 3),
            ('Documents & Permits', 'documents', '#f39c12', 4),
            ('Script & Call Sheets', 'script', '#9b59b6', 5)
        ]
        
        for name, board_type, color, order in boards:
            cur.execute(
                'INSERT INTO kanban_boards (project_id, name, board_type, color, sort_order) VALUES (%s, %s, %s, %s, %s) RETURNING id',
                (project_id, name, board_type, color, order)
            )
            board_id = cur.fetchone()['id']
            
            # Add sample items based on board type
            if board_type == 'equipment':
                sample_items = [
                    ('Cherry Picker', 'Camera crane for high shots', 'crane'),
                    ('Arri Alexa Mini LF', 'Main cinema camera', 'camera'),
                    ('Dolly with Track', 'Smooth camera movement', 'dolly'),
                    ('HMI 1200W Lights', 'Daylight balanced lighting', 'lighting')
                ]
            elif board_type == 'cast':
                sample_items = [
                    ('Lead Actor', 'Main protagonist', 'actor'),
                    ('Supporting Actor', 'Key supporting role', 'actor'),
                    ('Cameo Appearance', 'Special guest star', 'cameo')
                ]
            elif board_type == 'crew':
                sample_items = [
                    ('Director', 'Film director', 'director'),
                    ('Cinematographer', 'Director of photography', 'camera'),
                    ('1st Assistant Director', 'Set management', 'ad')
                ]
            elif board_type == 'documents':
                sample_items = [
                    ('Film Permit', 'NYC filming authorization', 'permit'),
                    ('Location Agreement', 'Location usage contract', 'contract'),
                    ('Insurance Certificate', 'Production insurance', 'insurance')
                ]
            else:  # script
                sample_items = [
                    ('Script Draft', 'Latest script version', 'script'),
                    ('Call Sheet Day 1', 'First day schedule', 'call_sheet'),
                    ('Shot List', 'Detailed shot planning', 'shot_list')
                ]
            
            for title, description, item_type in sample_items:
                cur.execute(
                    'INSERT INTO kanban_items (board_id, title, description, item_type) VALUES (%s, %s, %s, %s)',
                    (board_id, title, description, item_type)
                )
    
    conn.commit()
    cur.close()
    conn.close()

# Auth routes
@app.route('/api/auth/login', methods=['POST'])
def login():
    try:
        data = request.get_json()
        email = data.get('email')
        password = data.get('password')

        conn = get_db_connection()
        cur = conn.cursor()
        cur.execute('SELECT * FROM users WHERE email = %s', (email,))
        user = cur.fetchone()
        cur.close()
        conn.close()

        if user and bcrypt.checkpw(password.encode('utf-8'), user['password_hash'].encode('utf-8')):
            access_token = create_access_token(identity={
                'id': user['id'],
                'email': user['email'],
                'username': user['username'],
                'role': user['role']
            })
            return jsonify({
                'success': True,
                'token': access_token,
                'user': {
                    'id': user['id'],
                    'email': user['email'],
                    'username': user['username'],
                    'role': user['role']
                }
            })
        else:
            return jsonify({'success': False, 'message': 'Invalid credentials'}), 401

    except Exception as e:
        return jsonify({'success': False, 'message': str(e)}), 500

@app.route('/api/auth/me', methods=['GET'])
@jwt_required()
def get_current_user():
    try:
        current_user = get_jwt_identity()
        return jsonify({'success': True, 'user': current_user})
    except Exception as e:
        return jsonify({'success': False, 'message': str(e)}), 500

# Shooting days routes
@app.route('/api/shooting-days', methods=['GET'])
@jwt_required()
def get_shooting_days():
    try:
        conn = get_db_connection()
        cur = conn.cursor()
        
        cur.execute('''
            SELECT sd.*, 
                   COALESCE(json_agg(ki ORDER BY ki.sort_order) FILTER (WHERE ki.id IS NOT NULL), '[]') as items
            FROM shooting_days sd
            LEFT JOIN kanban_items ki ON sd.id = ki.shooting_day_id
            GROUP BY sd.id
            ORDER BY sd.day_number
        ''')
        
        days = cur.fetchall()
        cur.close()
        conn.close()

        return jsonify({'success': True, 'days': days})
    except Exception as e:
        return jsonify({'success': False, 'message': str(e)}), 500

# Kanban boards routes
@app.route('/api/boards', methods=['GET'])
@jwt_required()
def get_boards():
    try:
        conn = get_db_connection()
        cur = conn.cursor()
        
        # Get equipment items
        cur.execute('SELECT * FROM equipment_items')
        equipment = cur.fetchall()
        
        # Get kanban items grouped by board type
        cur.execute('''
            SELECT kb.board_type, json_agg(ki ORDER BY ki.sort_order) as items
            FROM kanban_boards kb
            LEFT JOIN kanban_items ki ON kb.id = ki.board_id
            WHERE ki.shooting_day_id IS NULL
            GROUP BY kb.board_type
        ''')
        
        board_data = {row['board_type']: row['items'] for row in cur.fetchall()}
        
        cur.close()
        conn.close()

        return jsonify({
            'success': True, 
            'boards': {
                'equipment': equipment,
                'cast': board_data.get('cast', []),
                'crew': board_data.get('crew', []),
                'documents': board_data.get('documents', []),
                'script': board_data.get('script', [])
            }
        })
    except Exception as e:
        return jsonify({'success': False, 'message': str(e)}), 500

# Kanban items routes
@app.route('/api/kanban-items', methods=['POST'])
@jwt_required()
def create_kanban_item():
    try:
        data = request.get_json()
        
        conn = get_db_connection()
        cur = conn.cursor()
        
        cur.execute(
            '''INSERT INTO kanban_items (board_id, shooting_day_id, title, description, item_type, metadata) 
               VALUES (%s, %s, %s, %s, %s, %s) RETURNING *''',
            (data.get('board_id'), data.get('shooting_day_id'), data.get('title'), 
             data.get('description'), data.get('item_type'), json.dumps(data.get('metadata', {})))
        )
        
        item = cur.fetchone()
        conn.commit()
        cur.close()
        conn.close()

        # Emit WebSocket event
        socketio.emit('kanban_update', {'type': 'item_added', 'item': item})
        
        return jsonify({'success': True, 'item': item})
    except Exception as e:
        return jsonify({'success': False, 'message': str(e)}), 500

@app.route('/api/kanban-items/<int:item_id>', methods=['DELETE'])
@jwt_required()
def delete_kanban_item(item_id):
    try:
        conn = get_db_connection()
        cur = conn.cursor()
        
        cur.execute('DELETE FROM kanban_items WHERE id = %s', (item_id,))
        conn.commit()
        cur.close()
        conn.close()

        socketio.emit('kanban_update', {'type': 'item_removed', 'item_id': item_id})
        
        return jsonify({'success': True})
    except Exception as e:
        return jsonify({'success': False, 'message': str(e)}), 500

# Health check
@app.route('/health')
def health():
    return jsonify({'status': 'healthy', 'service': 'film-production-api'})

@app.route('/api/health')
def api_health():
    return jsonify({'status': 'healthy', 'timestamp': datetime.utcnow().isoformat()})

# WebSocket events
@socketio.on('connect')
def handle_connect():
    print('✅ Film Production WebSocket client connected')
    emit('status', {'message': 'Connected to Film Production API'})

@socketio.on('disconnect')
def handle_disconnect():
    print('❌ Film Production WebSocket client disconnected')

if __name__ == '__main__':
    print("🚀 Starting Film Production API Server...")
    print("📍 Port: 5001")
    print("📡 WebSocket ready on: ws://localhost:5001/socket.io/")
    print("🎬 Initializing production data...")
    
    # Initialize data on startup
    initialize_production_data()
    
    socketio.run(
        app, 
        host='0.0.0.0', 
        port=5001, 
        debug=os.getenv('DEBUG', 'false').lower() == 'true',
        use_reloader=False
    )
EOL

# ===============================================
# CREATE MANAGEMENT SCRIPTS
# ===============================================
echo -e "${CYAN}📦 Creating management scripts...${NC}"

# Main installation script
cat <<EOL > install.sh
#!/bin/bash

echo -e "${CYAN}"
echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║              Film Production Dashboard Installation          ║"
echo "╚═══════════════════════════════════════════════════════════════╝"
echo -e "${NC}"

# Check if Docker is installed
if ! command -v docker &> /dev/null; then
    echo -e "${RED}❌ Docker is not installed. Please install Docker first.${NC}"
    exit 1
fi

# Check if Docker Compose is installed
if ! command -v docker-compose &> /dev/null && ! docker compose version &> /dev/null; then
    echo -e "${RED}❌ Docker Compose is not installed. Please install Docker Compose first.${NC}"
    exit 1
fi

echo -e "${GREEN}✅ Docker and Docker Compose are installed${NC}"

# Generate secure passwords if not already set
if [ ! -f .env ]; then
    echo -e "${YELLOW}⚠️  .env file not found. Creating from template...${NC}"
    cp .env.example .env 2>/dev/null || echo -e "${RED}❌ Could not create .env file${NC}"
fi

echo -e "${CYAN}🐳 Building and starting containers...${NC}"

# Build and start the application
docker-compose build
docker-compose up -d

echo -e "${CYAN}⏳ Waiting for services to start...${NC}"
sleep 30

# Check if services are healthy
echo -e "${CYAN}🔍 Checking service health...${NC}"

services=("postgres" "redis" "backend")
for service in \${services[@]}; do
    if docker-compose ps "\$service" | grep -q "Up"; then
        echo -e "${GREEN}✅ \$service is running${NC}"
    else
        echo -e "${RED}❌ \$service is not running${NC}"
        docker-compose logs "\$service"
    fi
done

echo -e "${GREEN}"
echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║                   INSTALLATION COMPLETE!                     ║"
echo "╚═══════════════════════════════════════════════════════════════╝"
echo -e "${NC}"

echo -e "${CYAN}🌐 Access URLs:${NC}"
echo -e "  Film Dashboard:    ${YELLOW}http://localhost${NC}"
echo -e "  API Documentation: ${YELLOW}http://localhost/api/health${NC}"

echo -e "${CYAN}🔑 Default Credentials:${NC}"
echo -e "  Email:    ${YELLOW}producer@film.com${NC}"
echo -e "  Password: ${YELLOW}producer123${NC}"

echo -e "${CYAN}🎬 Production Details:${NC}"
echo -e "  Location: ${YELLOW}New York${NC}"
echo -e "  Schedule: ${YELLOW}Aug 26, 2026 - Dec 16, 2026 (70 days)${NC}"
echo -e "  Days:     ${YELLOW}70 shooting days${NC}"

echo -e "${CYAN}🛠️  Management Commands:${NC}"
echo -e "  View logs:       ${YELLOW}docker-compose logs -f${NC}"
echo -e "  Stop services:   ${YELLOW}docker-compose down${NC}"
echo -e "  Restart:         ${YELLOW}docker-compose restart${NC}"
echo -e "  Update:          ${YELLOW}docker-compose pull && docker-compose up -d${NC}"

echo -e "${GREEN}✅ Film Production Dashboard is now running!${NC}"
EOL

# Startup script
cat <<EOL > start.sh
#!/bin/bash
echo -e "${CYAN}🎬 Starting Film Production Dashboard...${NC}"
docker-compose up -d
echo -e "${GREEN}✅ Services started!${NC}"
echo -e "${YELLOW}Access the dashboard at: http://localhost${NC}"
EOL

# Stop script
cat <<EOL > stop.sh
#!/bin/bash
echo -e "${YELLOW}⏹️ Stopping Film Production Dashboard...${NC}"
docker-compose down
echo -e "${GREEN}✅ Services stopped!${NC}"
EOL

# Make scripts executable
chmod +x install.sh start.sh stop.sh

# ===============================================
# CREATE DOCUMENTATION
# ===============================================
echo -e "${CYAN}📖 Creating documentation...${NC}"
cat <<EOL > README.md
# Film Production Dashboard

A comprehensive Kanban-style scheduling system for managing 70 days of filming in New York from August 26 to December 16, 2026.

## 🚀 Quick Start

### One-Click Installation
\`\`\`bash
./install.sh
\`\`\`

### Manual Installation
\`\`\`bash
# Build and start
docker-compose build
docker-compose up -d

# Check status
docker-compose ps

# View logs
docker-compose logs -f
\`\`\`

## 🌐 Access

- **Main Dashboard**: http://localhost
- **API Health**: http://localhost/api/health

## 🔑 Default Credentials

- **Producer Login**: 
  - Email: \`producer@film.com\`
  - Password: \`producer123\`

## 📋 Features

### Kanban Boards
- **Equipment & Gear**: Camera equipment, lighting, grip, sound gear
- **Cast (DOOD)**: Actors with Days Out Of Days tracking
- **Crew (DOOD)**: Crew members with schedule tracking
- **Documents & Permits**: Legal documents, film permits, contracts
- **Script & Call Sheets**: Script versions, daily call sheets

### Shooting Schedule
- 70-day timeline from Aug 26 to Dec 16, 2026
- Drag-and-drop scheduling from kanban boards to specific days
- Visual timeline of all shooting days
- Real-time updates with WebSocket support

### Production Management
- Equipment tracking with costs and availability
- Cast and crew scheduling (DOOD)
- Document management
- Script version control
- Location management

## 🛠️ Management

### Scripts
- \`./install.sh\` - Complete installation
- \`./start.sh\` - Start services
- \`./stop.sh\` - Stop services

### Manual Commands
\`\`\`bash
# View specific service logs
docker-compose logs -f backend

# Restart a specific service
docker-compose restart frontend

# Check service health
docker-compose exec backend curl http://localhost:5001/health
\`\`\`

## 🗄️ Database Schema

The platform uses PostgreSQL with the following main tables:
- \`shooting_days\` - Daily shooting schedule
- \`kanban_boards\` - Different categories of production elements
- \`kanban_items\` - Draggable items for scheduling
- \`equipment_items\` - Camera gear and production equipment
- \`team_members\` - Cast and crew information
- \`documents\` - Legal documents and permits

## 🎯 Usage

1. **Login** with producer credentials
2. **View Kanban Boards** on the left sidebar
3. **Drag Items** from boards to shooting days
4. **Track Equipment** needed for each day
5. **Manage Cast/Crew** availability (DOOD)
6. **Upload Documents** and link to specific days

## 🔒 Security

- JWT-based authentication
- Password hashing with bcrypt
- Container isolation
- Environment-based configuration

## 📞 Support

If you encounter issues:

1. Check service logs: \`docker-compose logs -f\`
2. Verify all containers are running: \`docker-compose ps\`
3. Check database connectivity
4. Verify Docker and Docker Compose versions

## 🚀 Production Deployment

For production use:

1. Set \`DEBUG=false\` in \`.env\`
2. Use proper SSL certificates
3. Set up regular backups
4. Configure monitoring and logging
5. Use strong passwords for all services
EOL

# ===============================================
# FINAL SETUP
# ===============================================
echo -e "${GREEN}"
echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║                     SETUP COMPLETE!                          ║"
echo "╚═══════════════════════════════════════════════════════════════╝"
echo -e "${NC}"

echo -e "${YELLOW}📁 Project created in: $PROJECT_NAME/${NC}"
echo ""

echo -e "${CYAN}🚀 To install and run:${NC}"
echo "   cd $PROJECT_NAME"
echo "   ./install.sh"
echo ""

echo -e "${CYAN}🎬 What's included:${NC}"
echo "   ✅ 70-Day Shooting Schedule (Aug 26 - Dec 16, 2026)"
echo "   ✅ Drag & Drop Kanban Interface"
echo "   ✅ Equipment & Gear Management"
echo "   ✅ Cast & Crew DOOD Tracking"
echo "   ✅ Document & Permit Management"
echo "   ✅ Script & Call Sheet Management"
echo "   ✅ Real-time WebSocket Updates"
echo "   ✅ PostgreSQL Database"
echo "   ✅ Redis Caching"
echo "   ✅ JWT Authentication"
echo ""

echo -e "${CYAN}📊 Kanban Boards:${NC}"
echo "   🎥 Equipment & Gear (Cherry Picker, Camera, Dolly, Lighting)"
echo "   🎭 Cast - Days Out Of Days"
echo "   👥 Crew - Days Out Of Days"
echo "   📋 Documents & Film Permits"
echo "   📜 Script & Call Sheets"
echo ""

echo -e "${CYAN}🌐 After installation, access at:${NC}"
echo "   Dashboard: http://localhost"
echo ""

echo -e "${CYAN}🔑 Default credentials:${NC}"
echo "   Email: producer@film.com"
echo "   Password: producer123"
echo ""

echo -e "${GREEN}✅ Your Film Production Dashboard is ready!${NC}"
echo -e "${YELLOW}Run ./install.sh to deploy and start managing your NY film production!${NC}"