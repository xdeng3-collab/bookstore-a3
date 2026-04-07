#!/bin/bash

# Deployment script for A2 Bookstore Microservices
# This script helps deploy services to EC2 instances

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
KEY_FILE="${KEY_FILE:-labsuser.pem}"
RDS_ENDPOINT="${RDS_ENDPOINT}"
DB_PASSWORD="${DB_PASSWORD}"
DB_USER="${DB_USER:-admin}"
DB_NAME="${DB_NAME:-bookstore}"
GEMINI_API_KEY="${GEMINI_API_KEY}"
INTERNAL_ALB_DNS="${INTERNAL_ALB_DNS}"

# EC2 Instance IPs (set these)
EC2A_IP="${EC2A_IP}"
EC2B_IP="${EC2B_IP}"
EC2C_IP="${EC2C_IP}"
EC2D_IP="${EC2D_IP}"

echo -e "${GREEN}=== A2 Bookstore Deployment Script ===${NC}\n"

# Check required variables
check_variables() {
    local missing=0
    
    if [ -z "$RDS_ENDPOINT" ]; then
        echo -e "${RED}Error: RDS_ENDPOINT not set${NC}"
        missing=1
    fi
    
    if [ -z "$DB_PASSWORD" ]; then
        echo -e "${RED}Error: DB_PASSWORD not set${NC}"
        missing=1
    fi
    
    if [ -z "$GEMINI_API_KEY" ]; then
        echo -e "${YELLOW}Warning: GEMINI_API_KEY not set (LLM integration will fail)${NC}"
    fi
    
    if [ -z "$INTERNAL_ALB_DNS" ]; then
        echo -e "${RED}Error: INTERNAL_ALB_DNS not set${NC}"
        missing=1
    fi
    
    if [ -z "$EC2A_IP" ] || [ -z "$EC2B_IP" ] || [ -z "$EC2C_IP" ] || [ -z "$EC2D_IP" ]; then
        echo -e "${RED}Error: EC2 instance IPs not set${NC}"
        missing=1
    fi
    
    if [ ! -f "$KEY_FILE" ]; then
        echo -e "${RED}Error: Key file $KEY_FILE not found${NC}"
        missing=1
    fi
    
    if [ $missing -eq 1 ]; then
        echo -e "\n${YELLOW}Please set the required environment variables:${NC}"
        echo "export RDS_ENDPOINT=your-rds-endpoint"
        echo "export DB_PASSWORD=your-db-password"
        echo "export GEMINI_API_KEY=your-gemini-key"
        echo "export INTERNAL_ALB_DNS=your-internal-alb-dns"
        echo "export EC2A_IP=your-ec2a-ip"
        echo "export EC2B_IP=your-ec2b-ip"
        echo "export EC2C_IP=your-ec2c-ip"
        echo "export EC2D_IP=your-ec2d-ip"
        exit 1
    fi
}

# Setup Docker on EC2 instance
setup_docker() {
    local ip=$1
    local name=$2
    
    echo -e "${GREEN}Setting up Docker on $name ($ip)...${NC}"
    
    ssh -i "$KEY_FILE" -o StrictHostKeyChecking=no ec2-user@$ip << 'EOF'
        sudo yum update -y
        sudo yum install docker -y
        sudo service docker start
        sudo usermod -a -G docker ec2-user
EOF
    
    echo -e "${GREEN}Docker setup complete on $name${NC}\n"
}

# Deploy service to EC2
deploy_service() {
    local ip=$1
    local service_dir=$2
    local service_name=$3
    local port=$4
    local env_vars=$5
    
    echo -e "${GREEN}Deploying $service_name to $ip...${NC}"
    
    # Create temp directory
    local temp_dir="/tmp/deploy-$service_name-$$"
    mkdir -p "$temp_dir"
    
    # Copy service files
    cp -r "$service_dir"/* "$temp_dir/"
    
    # Remove node_modules and .env if they exist
    rm -rf "$temp_dir/node_modules"
    rm -f "$temp_dir/.env"
    
    # Create tarball
    tar -czf "$temp_dir.tar.gz" -C "$temp_dir" .
    
    # Copy to EC2
    scp -i "$KEY_FILE" -o StrictHostKeyChecking=no "$temp_dir.tar.gz" ec2-user@$ip:~/
    
    # Deploy on EC2
    ssh -i "$KEY_FILE" -o StrictHostKeyChecking=no ec2-user@$ip << EOF
        # Stop and remove existing container
        docker stop $service_name 2>/dev/null || true
        docker rm $service_name 2>/dev/null || true
        
        # Extract files
        rm -rf ~/$service_name
        mkdir -p ~/$service_name
        tar -xzf ~/$temp_dir.tar.gz -C ~/$service_name
        
        # Build image
        cd ~/$service_name
        docker build -t $service_name .
        
        # Run container
        docker run -d -p $port:$port $env_vars --name $service_name $service_name
        
        # Cleanup
        rm ~/$temp_dir.tar.gz
        
        # Show status
        echo "Container status:"
        docker ps | grep $service_name
EOF
    
    # Cleanup local temp files
    rm -rf "$temp_dir" "$temp_dir.tar.gz"
    
    echo -e "${GREEN}$service_name deployed successfully${NC}\n"
}

# Deploy to EC2BookstoreA (Web BFF + Customer Service)
deploy_ec2a() {
    echo -e "${YELLOW}=== Deploying to EC2BookstoreA ===${NC}\n"
    
    setup_docker "$EC2A_IP" "EC2BookstoreA"
    
    # Deploy Customer Service
    deploy_service "$EC2A_IP" \
        "./customer-service" \
        "customer-service" \
        "3000" \
        "-e DB_HOST=$RDS_ENDPOINT -e DB_USER=$DB_USER -e DB_PASSWORD=$DB_PASSWORD -e DB_NAME=$DB_NAME"
    
    # Deploy Web BFF
    deploy_service "$EC2A_IP" \
        "./web-bff" \
        "web-bff" \
        "80" \
        "-e URL_BASE_BACKEND_SERVICES=http://$INTERNAL_ALB_DNS:3000"
}

# Deploy to EC2BookstoreB (Web BFF + Book Service)
deploy_ec2b() {
    echo -e "${YELLOW}=== Deploying to EC2BookstoreB ===${NC}\n"
    
    setup_docker "$EC2B_IP" "EC2BookstoreB"
    
    # Deploy Book Service
    deploy_service "$EC2B_IP" \
        "./book-service" \
        "book-service" \
        "3000" \
        "-e DB_HOST=$RDS_ENDPOINT -e DB_USER=$DB_USER -e DB_PASSWORD=$DB_PASSWORD -e DB_NAME=$DB_NAME -e GEMINI_API_KEY=$GEMINI_API_KEY"
    
    # Deploy Web BFF
    deploy_service "$EC2B_IP" \
        "./web-bff" \
        "web-bff" \
        "80" \
        "-e URL_BASE_BACKEND_SERVICES=http://$INTERNAL_ALB_DNS:3000"
}

# Deploy to EC2BookstoreC (Mobile BFF + Book Service)
deploy_ec2c() {
    echo -e "${YELLOW}=== Deploying to EC2BookstoreC ===${NC}\n"
    
    setup_docker "$EC2C_IP" "EC2BookstoreC"
    
    # Deploy Book Service
    deploy_service "$EC2C_IP" \
        "./book-service" \
        "book-service" \
        "3000" \
        "-e DB_HOST=$RDS_ENDPOINT -e DB_USER=$DB_USER -e DB_PASSWORD=$DB_PASSWORD -e DB_NAME=$DB_NAME -e GEMINI_API_KEY=$GEMINI_API_KEY"
    
    # Deploy Mobile BFF
    deploy_service "$EC2C_IP" \
        "./mobile-bff" \
        "mobile-bff" \
        "80" \
        "-e URL_BASE_BACKEND_SERVICES=http://$INTERNAL_ALB_DNS:3000"
}

# Deploy to EC2BookstoreD (Mobile BFF + Customer Service)
deploy_ec2d() {
    echo -e "${YELLOW}=== Deploying to EC2BookstoreD ===${NC}\n"
    
    setup_docker "$EC2D_IP" "EC2BookstoreD"
    
    # Deploy Customer Service
    deploy_service "$EC2D_IP" \
        "./customer-service" \
        "customer-service" \
        "3000" \
        "-e DB_HOST=$RDS_ENDPOINT -e DB_USER=$DB_USER -e DB_PASSWORD=$DB_PASSWORD -e DB_NAME=$DB_NAME"
    
    # Deploy Mobile BFF
    deploy_service "$EC2D_IP" \
        "./mobile-bff" \
        "mobile-bff" \
        "80" \
        "-e URL_BASE_BACKEND_SERVICES=http://$INTERNAL_ALB_DNS:3000"
}

# Main deployment
main() {
    check_variables
    
    echo -e "${GREEN}Starting deployment...${NC}\n"
    echo "RDS Endpoint: $RDS_ENDPOINT"
    echo "Internal ALB: $INTERNAL_ALB_DNS"
    echo "EC2A IP: $EC2A_IP"
    echo "EC2B IP: $EC2B_IP"
    echo "EC2C IP: $EC2C_IP"
    echo "EC2D IP: $EC2D_IP"
    echo ""
    
    read -p "Continue with deployment? (y/n) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Deployment cancelled"
        exit 0
    fi
    
    deploy_ec2a
    deploy_ec2b
    deploy_ec2c
    deploy_ec2d
    
    echo -e "${GREEN}=== Deployment Complete ===${NC}\n"
    echo -e "${YELLOW}Next steps:${NC}"
    echo "1. Verify all containers are running"
    echo "2. Check ALB target health"
    echo "3. Test the endpoints"
    echo "4. Clear database before submission"
}

# Run main function
main
