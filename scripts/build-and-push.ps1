# PowerShell script to build and push Docker images
# Usage: .\build-and-push.ps1 -DockerRegistry <your-registry>

param(
    [Parameter(Mandatory=$true)]
    [string]$DockerRegistry
)

Write-Host "=== Building and Pushing Docker Images ===" -ForegroundColor Green
Write-Host "Registry: $DockerRegistry" -ForegroundColor Cyan

$services = @(
    @{Name="book-service"; Path="..\book-service"},
    @{Name="customer-service"; Path="..\customer-service"},
    @{Name="web-bff"; Path="..\web-bff"},
    @{Name="mobile-bff"; Path="..\mobile-bff"},
    @{Name="crm-service"; Path="..\crm-service"}
)

foreach ($service in $services) {
    $serviceName = $service.Name
    $servicePath = $service.Path
    $imageTag = "$DockerRegistry/${serviceName}:latest"
    
    Write-Host "`n[Building] $serviceName" -ForegroundColor Cyan
    
    # Build the image
    docker build -t $imageTag $servicePath
    
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Error: Failed to build $serviceName" -ForegroundColor Red
        exit 1
    }
    
    Write-Host "[Pushing] $serviceName to registry" -ForegroundColor Cyan
    
    # Push the image
    docker push $imageTag
    
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Error: Failed to push $serviceName" -ForegroundColor Red
        exit 1
    }
    
    Write-Host "[Success] $serviceName built and pushed" -ForegroundColor Green
}

Write-Host "`n=== All images built and pushed successfully ===" -ForegroundColor Green
Write-Host "`nImages:" -ForegroundColor Cyan
foreach ($service in $services) {
    Write-Host "  $DockerRegistry/$($service.Name):latest" -ForegroundColor White
}
