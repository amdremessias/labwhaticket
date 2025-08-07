#!/bin/bash

# Script de Deploy Simplificado com Docker para Whaticket Community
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

# Função para verificar se um comando existe
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Função para instalar Docker
install_docker() {
    log "Instalando Docker..."
    
    # Remover versões antigas
    sudo apt-get remove -y docker docker-engine docker.io containerd runc 2>/dev/null || true
    
    # Atualizar repositórios
    sudo apt-get update
    
    # Instalar dependências
    sudo apt-get install -y \
        apt-transport-https \
        ca-certificates \
        curl \
        gnupg \
        lsb-release
    
    # Adicionar chave GPG oficial do Docker
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
    
    # Adicionar repositório
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
    
    # Instalar Docker Engine
    sudo apt-get update
    sudo apt-get install -y docker-ce docker-ce-cli containerd.io
    
    # Adicionar usuário ao grupo docker
    sudo usermod -aG docker $USER
    
    log "Docker instalado com sucesso"
}

# Função para instalar Docker Compose
install_docker_compose() {
    log "Instalando Docker Compose..."
    
    # Baixar Docker Compose
    sudo curl -L "https://github.com/docker/compose/releases/download/v2.20.0/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
    
    # Tornar executável
    sudo chmod +x /usr/local/bin/docker-compose
    
    # Criar link simbólico
    sudo ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose
    
    log "Docker Compose instalado com sucesso"
}

# Função para clonar o projeto
clone_project() {
    log "Clonando projeto Whaticket Community..."
    
    if [ -d "whaticket-community" ]; then
        warn "Diretório whaticket-community já existe. Removendo..."
        rm -rf whaticket-community
    fi
    
    git clone https://github.com/canove/whaticket-community.git
    
    log "Projeto clonado com sucesso"
}

# Função para configurar arquivos .env
setup_env_files() {
    log "Configurando arquivos de ambiente..."
    
    # Gerar secrets
    JWT_SECRET=$(openssl rand -base64 32)
    JWT_REFRESH_SECRET=$(openssl rand -base64 32)
    
    # Backend .env
    cat > whaticket-community/backend/.env << EOF
NODE_ENV=production
BACKEND_URL=http://localhost:8080
FRONTEND_URL=http://localhost:3000
PROXY_PORT=8080
PORT=8080

DB_HOST=mysql
DB_DIALECT=mysql
DB_USER=whaticket
DB_PASS=whaticket123
DB_NAME=whaticket

JWT_SECRET=$JWT_SECRET
JWT_REFRESH_SECRET=$JWT_REFRESH_SECRET
EOF
    
    # Frontend .env
    cat > whaticket-community/frontend/.env << EOF
REACT_APP_BACKEND_URL=http://localhost:8080/
EOF
    
    log "Arquivos de ambiente configurados"
}

# Função para criar Dockerfiles se não existirem
create_dockerfiles() {
    log "Verificando e criando Dockerfiles..."
    
    # Dockerfile do Backend
    if [ ! -f "whaticket-community/backend/Dockerfile" ]; then
        cat > whaticket-community/backend/Dockerfile << 'EOF'
FROM node:18-alpine

WORKDIR /app

# Instalar dependências do sistema
RUN apk add --no-cache \
    chromium \
    nss \
    freetype \
    freetype-dev \
    harfbuzz \
    ca-certificates \
    ttf-freefont

# Configurar Puppeteer para usar Chromium instalado
ENV PUPPETEER_SKIP_CHROMIUM_DOWNLOAD=true \
    PUPPETEER_EXECUTABLE_PATH=/usr/bin/chromium-browser

# Copiar package.json e package-lock.json
COPY package*.json ./

# Instalar dependências
RUN npm ci --only=production

# Copiar código fonte
COPY . .

# Build da aplicação
RUN npm run build

# Expor porta
EXPOSE 8080

# Comando para iniciar a aplicação
CMD ["npm", "start"]
EOF
    fi
    
    # Dockerfile do Frontend
    if [ ! -f "whaticket-community/frontend/Dockerfile" ]; then
        cat > whaticket-community/frontend/Dockerfile << 'EOF'
FROM node:18-alpine as builder

WORKDIR /app

# Copiar package.json e package-lock.json
COPY package*.json ./

# Instalar dependências
RUN npm ci

# Copiar código fonte
COPY . .

# Build da aplicação
RUN npm run build

# Estágio de produção
FROM node:18-alpine

WORKDIR /app

# Instalar serve para servir arquivos estáticos
RUN npm install -g serve

# Copiar build do estágio anterior
COPY --from=builder /app/build ./build

# Expor porta
EXPOSE 3000

# Comando para servir a aplicação
CMD ["serve", "-s", "build", "-l", "3000"]
EOF
    fi
    
    log "Dockerfiles verificados/criados"
}

# Função para iniciar os serviços
start_services() {
    log "Iniciando serviços com Docker Compose..."
    
    # Parar serviços existentes
    docker-compose -f docker-compose-complete.yml down 2>/dev/null || true
    
    # Construir e iniciar serviços
    docker-compose -f docker-compose-complete.yml up --build -d
    
    log "Aguardando serviços inicializarem..."
    sleep 30
    
    # Executar migrações do banco
    log "Executando migrações do banco de dados..."
    docker-compose -f docker-compose-complete.yml exec -T backend npx sequelize db:migrate
    
    # Executar seeds
    log "Executando seeds do banco de dados..."
    docker-compose -f docker-compose-complete.yml exec -T backend npx sequelize db:seed:all
    
    log "Serviços iniciados com sucesso"
}

# Função para verificar status
check_status() {
    log "Verificando status dos serviços..."
    
    # Status dos containers
    docker-compose -f docker-compose-complete.yml ps
    
    # Verificar portas
    info "Verificando portas:"
    netstat -tlnp | grep -E ':(80|3000|8080|3306|9000)' || true
    
    # Testar conectividade
    log "Testando conectividade..."
    
    # Aguardar serviços estarem prontos
    sleep 10
    
    # Testar frontend
    if curl -s http://localhost:3000 > /dev/null; then
        info "✓ Frontend acessível em http://localhost:3000"
    else
        warn "✗ Frontend não está respondendo"
    fi
    
    # Testar backend
    if curl -s http://localhost:8080 > /dev/null; then
        info "✓ Backend acessível em http://localhost:8080"
    else
        warn "✗ Backend não está respondendo"
    fi
    
    # Testar Nginx
    if curl -s http://localhost > /dev/null; then
        info "✓ Nginx acessível em http://localhost"
    else
        warn "✗ Nginx não está respondendo"
    fi
}

# Função para mostrar informações finais
show_final_info() {
    log "Deploy concluído com sucesso!"
    echo
    info "=== INFORMAÇÕES DO DEPLOY ==="
    info "URL principal: http://localhost"
    info "Frontend direto: http://localhost:3000"
    info "Backend direto: http://localhost:8080"
    info "PHPMyAdmin: http://localhost:9000"
    echo
    info "=== CREDENCIAIS PADRÃO ==="
    info "Email: admin@whaticket.com"
    info "Senha: 123456"
    echo
    info "=== COMANDOS ÚTEIS ==="
    info "Ver logs: docker-compose -f docker-compose-complete.yml logs -f"
    info "Reiniciar: docker-compose -f docker-compose-complete.yml restart"
    info "Parar: docker-compose -f docker-compose-complete.yml down"
    info "Status: docker-compose -f docker-compose-complete.yml ps"
    echo
    warn "IMPORTANTE: Altere as senhas padrão após o primeiro login!"
    warn "Para produção, configure SSL/HTTPS no Nginx!"
}

# Função para cleanup em caso de erro
cleanup() {
    if [ $? -ne 0 ]; then
        error "Deploy falhou. Executando limpeza..."
        docker-compose -f docker-compose-complete.yml down 2>/dev/null || true
    fi
}

# Trap para cleanup
trap cleanup EXIT

# Função principal
main() {
    log "Iniciando deploy automatizado com Docker do Whaticket Community..."
    
    # Verificar sistema operacional
    if [[ ! -f /etc/lsb-release ]] || ! grep -q "Ubuntu" /etc/lsb-release; then
        warn "Este script foi testado apenas no Ubuntu. Continue por sua conta e risco."
        read -p "Deseja continuar? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            exit 1
        fi
    fi
    
    # Atualizar sistema
    log "Atualizando sistema..."
    sudo apt-get update && sudo apt-get upgrade -y
    
    # Instalar dependências básicas
    sudo apt-get install -y git curl wget
    
    # Instalar Docker se não existir
    if ! command_exists docker; then
        install_docker
        warn "Docker foi instalado. Você pode precisar fazer logout e login novamente."
        warn "Ou execute: newgrp docker"
    else
        info "Docker já está instalado: $(docker --version)"
    fi
    
    # Instalar Docker Compose se não existir
    if ! command_exists docker-compose; then
        install_docker_compose
    else
        info "Docker Compose já está instalado: $(docker-compose --version)"
    fi
    
    # Clonar projeto
    clone_project
    
    # Configurar arquivos .env
    setup_env_files
    
    # Criar Dockerfiles se necessário
    create_dockerfiles
    
    # Iniciar serviços
    start_services
    
    # Verificar status
    check_status
    
    # Mostrar informações finais
    show_final_info
}

# Executar função principal
main "$@"

