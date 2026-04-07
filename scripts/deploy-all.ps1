# Quick deployment script for all services
# Update these variables with your actual values

$KEY_FILE = "my-a2-key.pem"
$RDS_ENDPOINT = "bookstore-db-dev.cluster-ch462u0m8w6r.us-east-1.rds.amazonaws.com"
$DB_USER = "admin"
$DB_PASSWORD = "Admin123456"
$DB_NAME = "bookstore"
$GEMINI_API_KEY = ""  # Add your key if you have one
$INTERNAL_ALB_DNS = "internal-bookstore-dev-InternalALB-815137462.us-east-1.elb.amazonaws.com"

# EC2 Instance IPs
$EC2A_IP = "54.198.255.11"   # Web BFF + Customer Service
$EC2B_IP = "34.228.207.57"   # Web BFF + Book Service
$EC2C_IP = "54.237.115.198"  # Mobile BFF + Book Service
$EC2D_IP = "52.202.225.230"  # Mobile BFF + Customer Service

Write-Host "=== Deploying Services ===" -ForegroundColor Green

# Function to deploy a service
function Deploy-Service {
    param(
        [string]$IP,
        [string]$ServiceDir,
        [string]$ServiceName,
        [string]$Port,
        [string]$EnvVars
    )
    
    Write-Host "`nDeploying $ServiceName to $IP..." -ForegroundColor Yellow
    
    # Create temp directory and copy files
    $tempDir = "temp-$ServiceName"
    if (Test-Path $tempDir) { Remove-Item -Recurse -Force $tempDir }
    Copy-Item -Recurse $ServiceDir $tempDir
    
    # Remove node_modules
    if (Test-Path "$tempDir\node_modules") {
        Remove-Item -Recurse -Force "$tempDir\node_modules"
    }
    
    # Create tarball
    tar -czf "$tempDir.tar.gz" -C $tempDir .
    
    # Copy to EC2
    scp -i $KEY_FILE -o StrictHostKeyChecking=no "$tempDir.tar.gz" ec2-user@${IP}:~/
    
    # Deploy on EC2
    $deployScript = @"
docker stop $ServiceName 2>/dev/null || true
docker rm $ServiceName 2>/dev/null || true
rm -rf ~/$ServiceName
mkdir -p ~/$ServiceName
tar -xzf ~/$tempDir.tar.gz -C ~/$ServiceName
cd ~/$ServiceName
docker build -t $ServiceName .
docker run -d -p ${Port}:${Port} $EnvVars --name $ServiceName $ServiceName
rm ~/$tempDir.tar.gz
docker ps | grep $ServiceName
"@
    
    ssh -i $KEY_FILE -o StrictHostKeyChecking=no ec2-user@$IP $deployScript
    
    # Cleanup
    Remove-Item -Recurse -Force $tempDir
    Remove-Item -Force "$tempDir.tar.gz"
    
    Write-Host "$ServiceName deployed!" -ForegroundColor Green
}

# Deploy to EC2A (Web BFF + Customer Service)
if ($EC2A_IP) {
    Deploy-Service -IP $EC2A_IP -ServiceDir "customer-service" -ServiceName "customer-service" -Port "3000" `
        -EnvVars "-e DB_HOST=$RDS_ENDPOINT -e DB_USER=$DB_USER -e DB_PASSWORD=$DB_PASSWORD -e DB_NAME=$DB_NAME"
    
    Deploy-Service -IP $EC2A_IP -ServiceDir "web-bff" -ServiceName "web-bff" -Port "80" `
        -EnvVars "-e URL_BASE_BACKEND_SERVICES=http://${INTERNAL_ALB_DNS}:3000"
}

# Deploy to EC2B (Web BFF + Book Service)
if ($EC2B_IP) {
    Deploy-Service -IP $EC2B_IP -ServiceDir "book-service" -ServiceName "book-service" -Port "3000" `
        -EnvVars "-e DB_HOST=$RDS_ENDPOINT -e DB_USER=$DB_USER -e DB_PASSWORD=$DB_PASSWORD -e DB_NAME=$DB_NAME -e GEMINI_API_KEY=$GEMINI_API_KEY"
    
    Deploy-Service -IP $EC2B_IP -ServiceDir "web-bff" -ServiceName "web-bff" -Port "80" `
        -EnvVars "-e URL_BASE_BACKEND_SERVICES=http://${INTERNAL_ALB_DNS}:3000"
}

# Deploy to EC2C (Mobile BFF + Book Service)
if ($EC2C_IP) {
    Deploy-Service -IP $EC2C_IP -ServiceDir "book-service" -ServiceName "book-service" -Port "3000" `
        -EnvVars "-e DB_HOST=$RDS_ENDPOINT -e DB_USER=$DB_USER -e DB_PASSWORD=$DB_PASSWORD -e DB_NAME=$DB_NAME -e GEMINI_API_KEY=$GEMINI_API_KEY"
    
    Deploy-Service -IP $EC2C_IP -ServiceDir "mobile-bff" -ServiceName "mobile-bff" -Port "80" `
        -EnvVars "-e URL_BASE_BACKEND_SERVICES=http://${INTERNAL_ALB_DNS}:3000"
}

# Deploy to EC2D (Mobile BFF + Customer Service)
if ($EC2D_IP) {
    Deploy-Service -IP $EC2D_IP -ServiceDir "customer-service" -ServiceName "customer-service" -Port "3000" `
        -EnvVars "-e DB_HOST=$RDS_ENDPOINT -e DB_USER=$DB_USER -e DB_PASSWORD=$DB_PASSWORD -e DB_NAME=$DB_NAME"
    
    Deploy-Service -IP $EC2D_IP -ServiceDir "mobile-bff" -ServiceName "mobile-bff" -Port "80" `
        -EnvVars "-e URL_BASE_BACKEND_SERVICES=http://${INTERNAL_ALB_DNS}:3000"
}

Write-Host "`n=== Deployment Complete ===" -ForegroundColor Green
