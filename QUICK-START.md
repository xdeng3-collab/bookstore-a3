# A3 Quick Start Guide

## One-Time Setup (Before Deployment)

### 1. Create Gmail App Password
1. Go to https://myaccount.google.com/apppasswords
2. Create new app password
3. Save the 16-character password

### 2. Gather Information
You'll need:
- RDS Endpoint (from CloudFormation outputs)
- DB Username (e.g., "admin")
- DB Password (from CloudFormation parameters)
- Docker Registry (ECR or Docker Hub)
- Gmail email address
- Gmail app password
- Your Andrew ID

## Deployment Commands

### Step 1: Create Infrastructure (AWS Console)
```
1. Go to CloudFormation
2. Create Stack > Upload CF-A3-cmu.yml
3. Fill parameters:
   - VpcName: bookstore-dev
   - LabRoleARN: <from IAM>
   - DBUsername: admin
   - DBPassword: <your-password>
4. Wait 15-20 minutes
```

### Step 2: Grant EKS Access
```powershell
aws eks create-access-entry `
  --cluster-name bookstore-dev-BookstoreEKSCluster `
  --principal-arn <your-lab-role-arn> `
  --type STANDARD

aws eks associate-access-policy `
  --cluster-name bookstore-dev-BookstoreEKSCluster `
  --principal-arn <your-lab-role-arn> `
  --policy-arn arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy `
  --access-scope type=cluster
```

### Step 3: Initialize Databases
```powershell
cd scripts
.\init-databases.ps1 `
  -RdsEndpoint "your-rds.us-east-1.rds.amazonaws.com" `
  -DbUser "admin" `
  -DbPassword "your-password"
```

### Step 4: Build and Push Docker Images

**For AWS ECR:**
```powershell
# Create repositories
aws ecr create-repository --repository-name book-service
aws ecr create-repository --repository-name customer-service
aws ecr create-repository --repository-name web-bff
aws ecr create-repository --repository-name mobile-bff
aws ecr create-repository --repository-name crm-service

# Login
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin <account-id>.dkr.ecr.us-east-1.amazonaws.com

# Build and push
.\build-and-push.ps1 -DockerRegistry "<account-id>.dkr.ecr.us-east-1.amazonaws.com"
```

**For Docker Hub:**
```powershell
docker login
.\build-and-push.ps1 -DockerRegistry "yourusername"
```

### Step 5: Deploy to EKS
```powershell
.\setup-eks.ps1 `
  -ClusterName "bookstore-dev-BookstoreEKSCluster" `
  -DockerRegistry "<your-registry>" `
  -RdsEndpoint "your-rds.us-east-1.rds.amazonaws.com" `
  -DbUser "admin" `
  -DbPassword "your-password" `
  -SmtpUser "your-email@gmail.com" `
  -SmtpPassword "your-app-password" `
  -AndrewId "your-andrew-id"
```

### Step 6: Verify
```powershell
kubectl get pods -n bookstore-ns
kubectl get svc -n bookstore-ns
```

## Testing

### Generate JWT
```powershell
cd scripts
node generate-jwt.js
```

### Test Endpoints
```powershell
# Get web BFF URL
$WEB_BFF = kubectl get svc web-bff -n bookstore-ns -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'

# Status check
curl "http://${WEB_BFF}:80/status"

# Create customer (replace <TOKEN> with JWT from generate-jwt.js)
curl -X POST "http://${WEB_BFF}:80/customers" `
  -H "Authorization: Bearer <TOKEN>" `
  -H "Content-Type: application/json" `
  -d '{
    "userId": "test@example.com",
    "name": "Test User",
    "phone": "123-456-7890",
    "address": "123 Main St",
    "city": "Pittsburgh",
    "state": "PA",
    "zipcode": "15213"
  }'

# Add book
curl -X POST "http://${WEB_BFF}:80/books" `
  -H "Authorization: Bearer <TOKEN>" `
  -H "Content-Type: application/json" `
  -d '{
    "ISBN": "978-0321815736",
    "title": "Software Architecture in Practice",
    "Author": "Bass, L.",
    "description": "Comprehensive guide",
    "genre": "non-fiction",
    "price": 59.99,
    "quantity": 10
  }'

# Get related books (circuit breaker test)
curl "http://${WEB_BFF}:80/books/978-0321815736/related-books" `
  -H "Authorization: Bearer <TOKEN>"
```

## Useful Commands

```powershell
# View all resources
kubectl get all -n bookstore-ns

# View logs
kubectl logs -f <pod-name> -n bookstore-ns

# Restart deployment
kubectl rollout restart deployment/<name> -n bookstore-ns

# Delete everything
kubectl delete namespace bookstore-ns
```

## Common Issues

**Pods not starting:**
```powershell
kubectl describe pod <pod-name> -n bookstore-ns
```

**Can't connect to database:**
- Check RDS security group
- Verify credentials
- Ensure databases exist

**Email not sending:**
- Check Gmail app password
- View CRM logs: `kubectl logs -f <crm-pod> -n bookstore-ns`

## Submission

1. Ensure url.txt exists with format:
   ```
   http://<web-bff-url>:80
   http://<mobile-bff-url>:80
   <andrew-id>
   <email>
   ```

2. Zip/commit all files:
   - Source code (5 microservices)
   - K8s YAML files
   - Dockerfiles
   - url.txt

3. Submit to Gradescope

## Cleanup

```powershell
# Delete K8s resources
kubectl delete namespace bookstore-ns

# Delete CloudFormation stack (AWS Console)
```
