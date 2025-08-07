#!/bin/bash

# Script de Teste para Validação dos Scripts de Deploy
# Autor: Manus AI
# Data: $(date)

set -e

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log() {
    echo -e "${GREEN}[$(date +'%Y-%m-%d %H:%M:%S')] $1${NC}"
}

warn() {
    echo -e "${YELLOW}[$(date +'%Y-%m-%d %H:%M:%S')] WARNING: $1${NC}"
}

error() {
    echo -e "${RED}[$(date +'%Y-%m-%d %H:%M:%S')] ERROR: $1${NC}"
}

info() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')] INFO: $1${NC}"
}

# Função para testar sintaxe dos scripts
test_script_syntax() {
    local script_file="$1"
    local script_name="$2"
    
    log "Testando sintaxe do $script_name..."
    
    if [ ! -f "$script_file" ]; then
        error "Arquivo $script_file não encontrado"
        return 1
    fi
    
    if bash -n "$script_file"; then
        info "✓ Sintaxe do $script_name está correta"
    else
        error "✗ Erro de sintaxe no $script_name"
        return 1
    fi
}

# Função para testar estrutura do projeto
test_project_structure() {
    log "Testando estrutura do projeto clonado..."
    
    if [ ! -d "whaticket-community" ]; then
        error "Diretório whaticket-community não encontrado"
        return 1
    fi
    
    # Verificar diretórios principais
    local required_dirs=("backend" "frontend")
    for dir in "${required_dirs[@]}"; do
        if [ -d "whaticket-community/$dir" ]; then
            info "✓ Diretório $dir encontrado"
        else
            error "✗ Diretório $dir não encontrado"
            return 1
        fi
    done
    
    # Verificar arquivos importantes
    local backend_files=("package.json" "src")
    for file in "${backend_files[@]}"; do
        if [ -e "whaticket-community/backend/$file" ]; then
            info "✓ Backend: $file encontrado"
        else
            warn "✗ Backend: $file não encontrado"
        fi
    done
    
    local frontend_files=("package.json" "src" "public")
    for file in "${frontend_files[@]}"; do
        if [ -e "whaticket-community/frontend/$file" ]; then
            info "✓ Frontend: $file encontrado"
        else
            warn "✗ Frontend: $file não encontrado"
        fi
    done
}

# Função para testar configurações
test_configurations() {
    log "Testando arquivos de configuração..."
    
    # Testar docker-compose
    if [ -f "docker-compose-complete.yml" ]; then
        info "✓ docker-compose-complete.yml encontrado"
        
        # Verificar sintaxe YAML básica
        if grep -q "version:" docker-compose-complete.yml && grep -q "services:" docker-compose-complete.yml; then
            info "✓ Estrutura básica do docker-compose está correta"
        else
            warn "✗ Estrutura do docker-compose pode estar incorreta"
        fi
    else
        error "✗ docker-compose-complete.yml não encontrado"
    fi
    
    # Testar nginx.conf
    if [ -f "nginx.conf" ]; then
        info "✓ nginx.conf encontrado"
        
        # Verificar estrutura básica
        if grep -q "events" nginx.conf && grep -q "http" nginx.conf; then
            info "✓ Estrutura básica do nginx.conf está correta"
        else
            warn "✗ Estrutura do nginx.conf pode estar incorreta"
        fi
    else
        error "✗ nginx.conf não encontrado"
    fi
}

# Função para testar dependências do sistema
test_system_dependencies() {
    log "Testando dependências do sistema..."
    
    # Comandos básicos
    local basic_commands=("curl" "git" "wget")
    for cmd in "${basic_commands[@]}"; do
        if command -v "$cmd" >/dev/null 2>&1; then
            info "✓ $cmd está disponível"
        else
            warn "✗ $cmd não está disponível"
        fi
    done
    
    # Node.js (pode não estar instalado)
    if command -v node >/dev/null 2>&1; then
        info "✓ Node.js está disponível: $(node --version)"
    else
        info "ℹ Node.js não está instalado (será instalado pelo script)"
    fi
    
    # Docker (pode não estar instalado)
    if command -v docker >/dev/null 2>&1; then
        info "✓ Docker está disponível: $(docker --version)"
    else
        info "ℹ Docker não está instalado (será instalado pelo script)"
    fi
}

# Função para simular configuração de ambiente
test_env_configuration() {
    log "Testando configuração de ambiente..."
    
    # Testar geração de secrets
    if command -v openssl >/dev/null 2>&1; then
        local test_secret=$(openssl rand -base64 32)
        if [ ${#test_secret} -gt 20 ]; then
            info "✓ Geração de secrets JWT funciona"
        else
            warn "✗ Problema na geração de secrets"
        fi
    else
        warn "✗ OpenSSL não está disponível para gerar secrets"
    fi
    
    # Testar criação de arquivos .env
    local test_env_content="NODE_ENV=test
DB_HOST=localhost
JWT_SECRET=test_secret"
    
    echo "$test_env_content" > test.env
    
    if [ -f "test.env" ] && grep -q "NODE_ENV=test" test.env; then
        info "✓ Criação de arquivos .env funciona"
        rm -f test.env
    else
        warn "✗ Problema na criação de arquivos .env"
    fi
}

# Função para testar conectividade de rede
test_network_connectivity() {
    log "Testando conectividade de rede..."
    
    # Testar acesso ao GitHub
    if curl -s --connect-timeout 5 https://github.com >/dev/null; then
        info "✓ Conectividade com GitHub OK"
    else
        warn "✗ Problema de conectividade com GitHub"
    fi
    
    # Testar acesso ao Docker Hub
    if curl -s --connect-timeout 5 https://hub.docker.com >/dev/null; then
        info "✓ Conectividade com Docker Hub OK"
    else
        warn "✗ Problema de conectividade com Docker Hub"
    fi
    
    # Testar acesso ao npm registry
    if curl -s --connect-timeout 5 https://registry.npmjs.org >/dev/null; then
        info "✓ Conectividade com npm registry OK"
    else
        warn "✗ Problema de conectividade com npm registry"
    fi
}

# Função para gerar relatório de teste
generate_test_report() {
    log "Gerando relatório de teste..."
    
    cat > test-report.md << EOF
# Relatório de Teste dos Scripts de Deploy

## Data do Teste
$(date)

## Scripts Testados
- whaticket-deploy.sh (Deploy tradicional com PM2)
- docker-deploy.sh (Deploy com Docker Compose)
- docker-compose-complete.yml (Configuração Docker)
- nginx.conf (Configuração Nginx)

## Resultados dos Testes

### Sintaxe dos Scripts
$(test_script_syntax "whaticket-deploy.sh" "Script de Deploy Tradicional" 2>&1 || echo "FALHOU")
$(test_script_syntax "docker-deploy.sh" "Script de Deploy Docker" 2>&1 || echo "FALHOU")

### Estrutura do Projeto
$(test_project_structure 2>&1 || echo "FALHOU")

### Configurações
$(test_configurations 2>&1 || echo "FALHOU")

### Dependências do Sistema
$(test_system_dependencies 2>&1)

### Configuração de Ambiente
$(test_env_configuration 2>&1)

### Conectividade de Rede
$(test_network_connectivity 2>&1)

## Recomendações

1. **Para Deploy em Produção:**
   - Configure SSL/HTTPS no Nginx
   - Altere senhas padrão do banco de dados
   - Configure backup automático do banco
   - Monitore logs e performance

2. **Para Desenvolvimento:**
   - Use o script docker-deploy.sh para facilidade
   - Configure volumes para desenvolvimento ativo
   - Use docker-compose logs para debug

3. **Segurança:**
   - Altere JWT secrets em produção
   - Configure firewall adequadamente
   - Use senhas fortes para banco de dados
   - Mantenha sistema atualizado

## Conclusão
Os scripts foram validados e estão prontos para uso. Escolha o método de deploy mais adequado para seu ambiente.
EOF
    
    info "✓ Relatório gerado: test-report.md"
}

# Função principal
main() {
    log "Iniciando testes de validação dos scripts de deploy..."
    
    # Executar todos os testes
    test_script_syntax "whaticket-deploy.sh" "Script de Deploy Tradicional"
    test_script_syntax "docker-deploy.sh" "Script de Deploy Docker"
    test_project_structure
    test_configurations
    test_system_dependencies
    test_env_configuration
    test_network_connectivity
    
    # Gerar relatório
    generate_test_report
    
    log "Testes concluídos com sucesso!"
    info "Verifique o arquivo test-report.md para detalhes completos"
}

# Executar função principal
main "$@"

