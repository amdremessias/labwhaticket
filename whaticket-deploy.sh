#!/bin/bash

# Script de Deploy Automatizado para Whaticket Community
# Autor: Manus AI
# Data: $(date)

set -e  # Parar execução em caso de erro

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Função para log colorido
log() {
    echo -e "${GREEN}[$(date +'%Y-%m-%d %H:%M:%S')] $1${NC}"
}

warn() {
    echo -e "${YELLOW}[$(date +'%Y-%m-%d %H:%M:%S')] WARNING: $1${NC}"
}

error() {
    echo -e "${RED}[$(date +'%Y-%m-%d %H:%M:%S')] ERROR: $1${NC}"
    exit 1
}

info() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')] INFO: $1${NC}"
}

# Verificar se está rodando como root
if [ "$EUID" -eq 0 ]; then
    error "Este script não deve ser executado como root. Crie um usuário não-root primeiro."
fi

# Configurações padrão
PROJECT_DIR="$HOME/whaticket-community"
DB_NAME="whaticket"
DB_USER="whaticket"
DB_PASS="whaticket123"
DB_ROOT_PASS="rootpass123"
JWT_SECRET=$(openssl rand -base64 32)
JWT_REFRESH_SECRET=$(openssl rand -base64 32)

# Função para verificar se um comando existe
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Função para instalar Node.js
install_nodejs() {
    log "Instalando Node.js 18..."
    curl -fsSL https://deb.nodesource.com/setup_18.x | sudo -E bash -
    sudo apt-get install -y nodejs
    
    # Verificar instalação
    if command_exists node && command_exists npm; then
        log "Node.js $(node -v) e npm $(npm -v) instalados com sucesso"
    else
        error "Falha na instalação do Node.js"
    fi
}

# Função para instalar Docker
install_docker() {
    log "Instalando Docker..."
    sudo apt-get update
    sudo apt-get install -y apt-transport-https ca-certificates curl software-properties-common
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo apt-key add -
    sudo add-apt-repository "deb [arch=amd64] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable"
    sudo apt-get update
    sudo apt-get install -y docker-ce docker-ce-cli containerd.io
    
    # Adicionar usuário ao grupo docker
    sudo usermod -aG docker $USER
    
    # Instalar docker-compose
    sudo curl -L "https://github.com/docker/compose/releases/download/v2.20.0/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
    sudo chmod +x /usr/local/bin/docker-compose
    
    log "Docker instalado com sucesso"
}

# Função para instalar PM2
install_pm2() {
    log "Instalando PM2..."
    sudo npm install -g pm2
    log "PM2 instalado com sucesso"
}

# Função para instalar Nginx
install_nginx() {
    log "Instalando Nginx..."
    sudo apt-get update
    sudo apt-get install -y nginx
    sudo systemctl enable nginx
    log "Nginx instalado com sucesso"
}

# Função para instalar dependências do sistema
install_system_dependencies() {
    log "Atualizando sistema e instalando dependências..."
    sudo apt-get update && sudo apt-get upgrade -y
    
    # Dependências do Puppeteer
    sudo apt-get install -y libxshmfence-dev libgbm-dev wget unzip fontconfig locales \
        gconf-service libasound2 libatk1.0-0 libc6 libcairo2 libcups2 libdbus-1-3 \
        libexpat1 libfontconfig1 libgcc1 libgconf-2-4 libgdk-pixbuf2.0-0 libglib2.0-0 \
        libgtk-3-0 libnspr4 libpango-1.0-0 libpangocairo-1.0-0 libstdc++6 libx11-6 \
        libx11-xcb1 libxcb1 libxcomposite1 libxcursor1 libxdamage1 libxext6 libxfixes3 \
        libxi6 libxrandr2 libxrender1 libxss1 libxtst6 ca-certificates fonts-liberation \
        libappindicator1 libnss3 lsb-release xdg-utils
    
    # Outras dependências úteis
    sudo apt-get install -y git curl build-essential
    
    log "Dependências do sistema instaladas"
}

# Função para clonar o projeto
clone_project() {
    log "Clonando projeto Whaticket Community..."
    
    if [ -d "$PROJECT_DIR" ]; then
        warn "Diretório $PROJECT_DIR já existe. Removendo..."
        rm -rf "$PROJECT_DIR"
    fi
    
    git clone https://github.com/canove/whaticket-community.git "$PROJECT_DIR"
    cd "$PROJECT_DIR"
    
    log "Projeto clonado com sucesso"
}

# Função para configurar banco de dados
setup_database() {
    log "Configurando banco de dados MySQL..."
    
    # Parar container se já existir
    docker stop whaticketdb 2>/dev/null || true
    docker rm whaticketdb 2>/dev/null || true
    
    # Criar container MySQL
    docker run --name whaticketdb \
        -e MYSQL_ROOT_PASSWORD="$DB_ROOT_PASS" \
        -e MYSQL_DATABASE="$DB_NAME" \
        -e MYSQL_USER="$DB_USER" \
        -e MYSQL_PASSWORD="$DB_PASS" \
        --restart always \
        -p 3306:3306 \
        -d mariadb:latest \
        --character-set-server=utf8mb4 \
        --collation-server=utf8mb4_bin
    
    # Aguardar banco inicializar
    log "Aguardando banco de dados inicializar..."
    sleep 30
    
    log "Banco de dados configurado"
}

# Função para configurar backend
setup_backend() {
    log "Configurando backend..."
    
    cd "$PROJECT_DIR/backend"
    
    # Criar arquivo .env
    cat > .env << EOF
NODE_ENV=production
BACKEND_URL=http://localhost:8080
FRONTEND_URL=http://localhost:3000
PROXY_PORT=8080
PORT=8080

DB_HOST=localhost
DB_DIALECT=mysql
DB_USER=$DB_USER
DB_PASS=$DB_PASS
DB_NAME=$DB_NAME

JWT_SECRET=$JWT_SECRET
JWT_REFRESH_SECRET=$JWT_REFRESH_SECRET
EOF
    
    # Instalar dependências
    log "Instalando dependências do backend..."
    npm install
    
    # Build do projeto
    log "Fazendo build do backend..."
    npm run build
    
    # Executar migrações
    log "Executando migrações do banco..."
    npx sequelize db:migrate
    
    # Executar seeds
    log "Executando seeds do banco..."
    npx sequelize db:seed:all
    
    log "Backend configurado com sucesso"
}

# Função para configurar frontend
setup_frontend() {
    log "Configurando frontend..."
    
    cd "$PROJECT_DIR/frontend"
    
    # Criar arquivo .env
    cat > .env << EOF
REACT_APP_BACKEND_URL=http://localhost:8080/
EOF
    
    # Instalar dependências
    log "Instalando dependências do frontend..."
    npm install
    
    # Build do projeto
    log "Fazendo build do frontend..."
    npm run build
    
    log "Frontend configurado com sucesso"
}

# Função para configurar PM2
setup_pm2() {
    log "Configurando PM2..."
    
    cd "$PROJECT_DIR"
    
    # Criar arquivo de configuração do PM2
    cat > ecosystem.config.js << EOF
module.exports = {
  apps: [
    {
      name: 'whaticket-backend',
      cwd: './backend',
      script: 'dist/server.js',
      instances: 1,
      autorestart: true,
      watch: false,
      max_memory_restart: '1G',
      env: {
        NODE_ENV: 'production'
      }
    },
    {
      name: 'whaticket-frontend',
      cwd: './frontend',
      script: 'server.js',
      instances: 1,
      autorestart: true,
      watch: false,
      max_memory_restart: '512M',
      env: {
        NODE_ENV: 'production',
        PORT: 3000
      }
    }
  ]
};
EOF
    
    log "PM2 configurado com sucesso"
}

# Função para configurar Nginx
setup_nginx() {
    log "Configurando Nginx..."
    
    # Criar configuração do Nginx
    sudo tee /etc/nginx/sites-available/whaticket << EOF
server {
    listen 80;
    server_name localhost;

    # Frontend
    location / {
        proxy_pass http://localhost:3000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_cache_bypass \$http_upgrade;
    }

    # Backend API
    location /api {
        proxy_pass http://localhost:8080;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_cache_bypass \$http_upgrade;
    }
}
EOF
    
    # Habilitar site
    sudo ln -sf /etc/nginx/sites-available/whaticket /etc/nginx/sites-enabled/
    sudo rm -f /etc/nginx/sites-enabled/default
    
    # Testar configuração
    sudo nginx -t
    
    # Reiniciar Nginx
    sudo systemctl restart nginx
    
    log "Nginx configurado com sucesso"
}

# Função para iniciar serviços
start_services() {
    log "Iniciando serviços..."
    
    cd "$PROJECT_DIR"
    
    # Parar processos PM2 existentes
    pm2 delete all 2>/dev/null || true
    
    # Iniciar com PM2
    pm2 start ecosystem.config.js
    
    # Salvar configuração PM2
    pm2 save
    pm2 startup
    
    log "Serviços iniciados com sucesso"
}

# Função para verificar status
check_status() {
    log "Verificando status dos serviços..."
    
    # Verificar Docker
    if docker ps | grep -q whaticketdb; then
        info "✓ Banco de dados MySQL rodando"
    else
        warn "✗ Banco de dados MySQL não está rodando"
    fi
    
    # Verificar PM2
    pm2 status
    
    # Verificar Nginx
    if sudo systemctl is-active --quiet nginx; then
        info "✓ Nginx rodando"
    else
        warn "✗ Nginx não está rodando"
    fi
    
    # Verificar portas
    info "Verificando portas:"
    netstat -tlnp | grep -E ':(80|3000|8080|3306)' || true
}

# Função para mostrar informações finais
show_final_info() {
    log "Deploy concluído com sucesso!"
    echo
    info "=== INFORMAÇÕES DO DEPLOY ==="
    info "URL da aplicação: http://localhost"
    info "URL do frontend: http://localhost:3000"
    info "URL do backend: http://localhost:8080"
    info "Banco de dados: localhost:3306"
    echo
    info "=== CREDENCIAIS PADRÃO ==="
    info "Email: admin@whaticket.com"
    info "Senha: 123456"
    echo
    info "=== COMANDOS ÚTEIS ==="
    info "Ver logs: pm2 logs"
    info "Reiniciar serviços: pm2 restart all"
    info "Parar serviços: pm2 stop all"
    info "Status dos serviços: pm2 status"
    echo
    warn "IMPORTANTE: Altere as senhas padrão após o primeiro login!"
}

# Função principal
main() {
    log "Iniciando deploy automatizado do Whaticket Community..."
    
    # Verificar sistema operacional
    if [[ ! -f /etc/lsb-release ]] || ! grep -q "Ubuntu" /etc/lsb-release; then
        warn "Este script foi testado apenas no Ubuntu. Continue por sua conta e risco."
        read -p "Deseja continuar? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            exit 1
        fi
    fi
    
    # Instalar dependências do sistema
    install_system_dependencies
    
    # Instalar Node.js se não existir
    if ! command_exists node; then
        install_nodejs
    else
        info "Node.js já está instalado: $(node -v)"
    fi
    
    # Instalar Docker se não existir
    if ! command_exists docker; then
        install_docker
        warn "Docker foi instalado. Você precisa fazer logout e login novamente para usar o Docker sem sudo."
        warn "Ou execute: newgrp docker"
    else
        info "Docker já está instalado"
    fi
    
    # Instalar PM2 se não existir
    if ! command_exists pm2; then
        install_pm2
    else
        info "PM2 já está instalado"
    fi
    
    # Instalar Nginx se não existir
    if ! command_exists nginx; then
        install_nginx
    else
        info "Nginx já está instalado"
    fi
    
    # Clonar projeto
    clone_project
    
    # Configurar banco de dados
    setup_database
    
    # Configurar backend
    setup_backend
    
    # Configurar frontend
    setup_frontend
    
    # Configurar PM2
    setup_pm2
    
    # Configurar Nginx
    setup_nginx
    
    # Iniciar serviços
    start_services
    
    # Verificar status
    check_status
    
    # Mostrar informações finais
    show_final_info
}

# Executar função principal
main "$@"

