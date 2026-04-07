# PowerShell script to initialize databases on RDS
# Usage: .\init-databases.ps1 -RdsEndpoint <endpoint> -DbUser <user> -DbPassword <password>

param(
    [Parameter(Mandatory=$true)]
    [string]$RdsEndpoint,
    
    [Parameter(Mandatory=$true)]
    [string]$DbUser,
    
    [Parameter(Mandatory=$true)]
    [string]$DbPassword
)

Write-Host "=== Initializing Databases on RDS ===" -ForegroundColor Green
Write-Host "RDS Endpoint: $RdsEndpoint" -ForegroundColor Cyan

# Check if mysql client is available
$mysqlCmd = Get-Command mysql -ErrorAction SilentlyContinue

if (-not $mysqlCmd) {
    Write-Host "Error: mysql client not found. Please install MySQL client or MariaDB client." -ForegroundColor Red
    Write-Host "For Amazon Linux 2023: sudo dnf install mariadb105-server -y" -ForegroundColor Yellow
    exit 1
}

# Initialize Books database
Write-Host "`n[1/2] Creating books_db database..." -ForegroundColor Cyan
Get-Content ..\database\init-books.sql | mysql -h $RdsEndpoint -u $DbUser -p$DbPassword

if ($LASTEXITCODE -ne 0) {
    Write-Host "Error: Failed to create books_db" -ForegroundColor Red
    exit 1
}

Write-Host "[Success] books_db created" -ForegroundColor Green

# Initialize Customers database
Write-Host "`n[2/2] Creating customers_db database..." -ForegroundColor Cyan
Get-Content ..\database\init-customers.sql | mysql -h $RdsEndpoint -u $DbUser -p$DbPassword

if ($LASTEXITCODE -ne 0) {
    Write-Host "Error: Failed to create customers_db" -ForegroundColor Red
    exit 1
}

Write-Host "[Success] customers_db created" -ForegroundColor Green

Write-Host "`n=== Database Initialization Complete ===" -ForegroundColor Green
Write-Host "`nDatabases created:" -ForegroundColor Cyan
Write-Host "  - books_db (for Book service)" -ForegroundColor White
Write-Host "  - customers_db (for Customer service)" -ForegroundColor White
