# PowerShell script to set up EKS cluster and deploy services
# Prerequisites: AWS CLI, kubectl, and eksctl installed

param(
    [Parameter(Mandatory=$true)]
    [string]$ClusterName,
    
    [Parameter(Mandatory=$true)]
    [string]$DockerRegistry,
    
    [Parameter(Mandatory=$true)]
    [string]$RdsEndpoint,
    
    [Parameter(Mandatory=$true)]
    [string]$DbUser,
    
    [Parameter(Mandatory=$true)]
    [string]$DbPassword,
    
    [Parameter(Mandatory=$true)]
    [string]$SmtpUser,
    
    [Parameter(Mandatory=$true)]
    [string]$SmtpPassword,
    
    [Parameter(Mandatory=$true)]
    [string]$AndrewId
)

Write-Host "=== EKS Setup and Deployment Script ===" -ForegroundColor Green

# Step 1: Configure kubectl to use the EKS cluster
Write-Host "`n[1/6] Configuring kubectl for EKS cluster: $ClusterName" -ForegroundColor Cyan
aws eks update-kubeconfig --name $ClusterName --region us-east-1

if ($LASTEXITCODE -ne 0) {
    Write-Host "Error: Failed to configure kubectl" -ForegroundColor Red
    exit 1
}

# Step 2: Create namespace
Write-Host "`n[2/6] Creating Kubernetes namespace..." -ForegroundColor Cyan
kubectl apply -f ..\k8s\namespace.yaml

# Step 3: Update K8s deployment files with actual values
Write-Host "`n[3/6] Updating deployment files with configuration..." -ForegroundColor Cyan

$k8sFiles = @(
    "..\k8s\book-service-deployment.yaml",
    "..\k8s\customer-service-deployment.yaml",
    "..\k8s\web-bff-deployment.yaml",
    "..\k8s\mobile-bff-deployment.yaml",
    "..\k8s\crm-service-deployment.yaml"
)

foreach ($file in $k8sFiles) {
    Write-Host "  Updating $file"
    
    $content = Get-Content $file -Raw
    $content = $content -replace 'YOUR_DOCKER_REGISTRY', $DockerRegistry
    $content = $content -replace 'YOUR_RDS_ENDPOINT', $RdsEndpoint
    $content = $content -replace 'YOUR_DB_USER', $DbUser
    $content = $content -replace 'YOUR_DB_PASSWORD', $DbPassword
    $content = $content -replace 'YOUR_EMAIL@gmail.com', $SmtpUser
    $content = $content -replace 'YOUR_APP_PASSWORD', $SmtpPassword
    $content = $content -replace 'YOUR_ANDREW_ID', $AndrewId
    
    $tempFile = "$file.tmp"
    $content | Set-Content $tempFile
}

# Step 4: Deploy services to EKS
Write-Host "`n[4/6] Deploying services to EKS..." -ForegroundColor Cyan

$deploymentOrder = @(
    "..\k8s\book-service-deployment.yaml.tmp",
    "..\k8s\customer-service-deployment.yaml.tmp",
    "..\k8s\web-bff-deployment.yaml.tmp",
    "..\k8s\mobile-bff-deployment.yaml.tmp",
    "..\k8s\crm-service-deployment.yaml.tmp"
)

foreach ($deployment in $deploymentOrder) {
    $serviceName = Split-Path $deployment -Leaf
    Write-Host "  Deploying $serviceName"
    kubectl apply -f $deployment
    
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Warning: Deployment of $serviceName had issues" -ForegroundColor Yellow
    }
}

# Clean up temp files
foreach ($file in $k8sFiles) {
    Remove-Item "$file.tmp" -ErrorAction SilentlyContinue
}

# Step 5: Wait for LoadBalancers to get external IPs
Write-Host "`n[5/6] Waiting for LoadBalancers to get external IPs..." -ForegroundColor Cyan
Write-Host "This may take 2-3 minutes..." -ForegroundColor Yellow

Start-Sleep -Seconds 30

$maxAttempts = 20
$attempt = 0

while ($attempt -lt $maxAttempts) {
    $webBffService = kubectl get svc web-bff -n bookstore-ns -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>$null
    $mobileBffService = kubectl get svc mobile-bff -n bookstore-ns -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>$null
    
    if ($webBffService -and $mobileBffService) {
        Write-Host "`nLoadBalancers are ready!" -ForegroundColor Green
        Write-Host "  Web BFF: http://$webBffService`:80" -ForegroundColor Cyan
        Write-Host "  Mobile BFF: http://$mobileBffService`:80" -ForegroundColor Cyan
        
        # Create url.txt
        $urlContent = @"
http://$webBffService`:80
http://$mobileBffService`:80
$AndrewId
$SmtpUser
"@
        $urlContent | Set-Content "..\url.txt"
        Write-Host "`nCreated url.txt with service URLs" -ForegroundColor Green
        
        break
    }
    
    $attempt++
    Write-Host "  Attempt $attempt/$maxAttempts - Waiting for LoadBalancers..." -ForegroundColor Yellow
    Start-Sleep -Seconds 15
}

if ($attempt -eq $maxAttempts) {
    Write-Host "`nWarning: LoadBalancers not ready after $maxAttempts attempts" -ForegroundColor Yellow
    Write-Host "You can check status with: kubectl get svc -n bookstore-ns" -ForegroundColor Yellow
}

# Step 6: Display deployment status
Write-Host "`n[6/6] Deployment Status:" -ForegroundColor Cyan
kubectl get pods -n bookstore-ns
kubectl get svc -n bookstore-ns

Write-Host "`n=== Deployment Complete ===" -ForegroundColor Green
Write-Host "`nUseful commands:" -ForegroundColor Cyan
Write-Host "  View pods: kubectl get pods -n bookstore-ns" -ForegroundColor White
Write-Host "  View services: kubectl get svc -n bookstore-ns" -ForegroundColor White
Write-Host "  View logs: kubectl logs <pod-name> -n bookstore-ns" -ForegroundColor White
Write-Host "  Delete all: kubectl delete namespace bookstore-ns" -ForegroundColor White
