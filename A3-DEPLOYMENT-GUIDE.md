# Assignment A3 Deployment Guide

This guide provides step-by-step instructions for deploying the bookstore microservices to AWS EKS.

## Prerequisites

Before you begin, ensure you have the following installed and configured:

1. **AWS CLI** - [Installation Guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)
2. **kubectl** - Kubernetes command-line tool
3. **Docker** - For building container images
4. **Docker Registry Access** - AWS ECR or Docker Hub account

## Architecture Overview

### Microservices
- **Web BFF** (2 replicas) - Backend for Frontend for web app
- **Mobile BFF** (2 replicas) - Backend for Frontend for mobile app
- **Book Service** (1 replica) - Manages books with circuit breaker
- **Customer Service** (2 replicas) - Manages customers with Kafka producer
- **CRM Service** (1 replica) - Kafka consumer that sends welcome emails

### Infrastructure
- **EKS Cluster** - Kubernetes cluster on AWS
- **RDS Aurora MySQL** - Two databases (books_db, customers_db)
- **Kafka Cluster** - External Kafka brokers for async messaging
- **Load Balancers** - For Web and Mobile BFFs

## Step-by-Step Deployment

### Step 1: Set Up AWS Infrastructure

1. **Create CloudFormation Stack**
   ```powershell
   # Navigate to AWS Console > CloudFormation
   # Upload CF-A3-cmu.yml
   # Provide parameters:
   #   - VpcName: bookstore-dev
   #   - LabRoleARN: <your-lab-role-arn>
   #   - DBUsername: admin
   #   - DBPassword: <your-secure-password>
   ```

2. **Wait for Stack Creation** (15-20 minutes)
   - Note the RDS endpoint from CloudFormation outputs

3. **Grant EKS Access to Your User**
   ```powershell
   # In AWS Console > IAM > Roles > LabRole
   # Ensure it has AmazonEKSClusterAdminPolicy
   
   # Or via CLI:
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

### Step 2: Initialize Databases

1. **Connect to RDS and create databases**
   ```powershell
   cd scripts
   .\init-databases.ps1 `
     -RdsEndpoint "your-rds-endpoint.us-east-1.rds.amazonaws.com" `
     -DbUser "admin" `
     -DbPassword "your-password"
   ```

   Or manually:
   ```bash
   mysql -h your-rds-endpoint.us-east-1.rds.amazonaws.com -u admin -p < database/init-books.sql
   mysql -h your-rds-endpoint.us-east-1.rds.amazonaws.com -u admin -p < database/init-customers.sql
   ```

### Step 3: Set Up Email for CRM Service

1. **Create Gmail App Password**
   - Go to https://myaccount.google.com/apppasswords
   - Create a new app password
   - Save the 16-character password

2. **Note your configuration**
   - SMTP_USER: your-email@gmail.com
   - SMTP_PASSWORD: your-app-password
   - ANDREW_ID: your-andrew-id

### Step 4: Build and Push Docker Images

1. **Set up Docker Registry**
   
   For AWS ECR:
   ```powershell
   # Create ECR repositories
   aws ecr create-repository --repository-name book-service
   aws ecr create-repository --repository-name customer-service
   aws ecr create-repository --repository-name web-bff
   aws ecr create-repository --repository-name mobile-bff
   aws ecr create-repository --repository-name crm-service
   
   # Login to ECR
   aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin <account-id>.dkr.ecr.us-east-1.amazonaws.com
   ```
   
   For Docker Hub:
   ```powershell
   docker login
   ```

2. **Build and push images**
   ```powershell
   cd scripts
   .\build-and-push.ps1 -DockerRegistry "<your-registry>"
   
   # Examples:
   # ECR: .\build-and-push.ps1 -DockerRegistry "123456789.dkr.ecr.us-east-1.amazonaws.com"
   # Docker Hub: .\build-and-push.ps1 -DockerRegistry "yourusername"
   ```

### Step 5: Deploy to EKS

1. **Run the deployment script**
   ```powershell
   cd scripts
   .\setup-eks.ps1 `
     -ClusterName "bookstore-dev-BookstoreEKSCluster" `
     -DockerRegistry "<your-registry>" `
     -RdsEndpoint "your-rds-endpoint.us-east-1.rds.amazonaws.com" `
     -DbUser "admin" `
     -DbPassword "your-password" `
     -SmtpUser "your-email@gmail.com" `
     -SmtpPassword "your-app-password" `
     -AndrewId "your-andrew-id"
   ```

2. **Wait for deployment** (2-3 minutes)
   - The script will create url.txt with your service URLs

### Step 6: Verify Deployment

1. **Check pod status**
   ```powershell
   kubectl get pods -n bookstore-ns
   ```
   
   All pods should be in "Running" state.

2. **Check services**
   ```powershell
   kubectl get svc -n bookstore-ns
   ```
   
   Note the EXTERNAL-IP for web-bff and mobile-bff.

3. **View logs**
   ```powershell
   kubectl logs -f <pod-name> -n bookstore-ns
   ```

### Step 7: Test the Application

1. **Generate JWT token**
   ```powershell
   cd scripts
   node generate-jwt.js
   ```

2. **Test endpoints using Postman or curl**
   ```powershell
   # Get status
   curl http://<web-bff-url>/status
   
   # Create customer (with Authorization header)
   curl -X POST http://<web-bff-url>/customers `
     -H "Authorization: Bearer <jwt-token>" `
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
   curl -X POST http://<web-bff-url>/books `
     -H "Authorization: Bearer <jwt-token>" `
     -H "Content-Type: application/json" `
     -d '{
       "ISBN": "978-0321815736",
       "title": "Software Architecture in Practice",
       "Author": "Bass, L.",
       "description": "A comprehensive guide",
       "genre": "non-fiction",
       "price": 59.99,
       "quantity": 10
     }'
   
   # Get related books (test circuit breaker)
   curl http://<web-bff-url>/books/978-0321815736/related-books `
     -H "Authorization: Bearer <jwt-token>"
   ```

3. **Check email**
   - After creating a customer, check the email inbox
   - You should receive a welcome email

## Testing Circuit Breaker

The circuit breaker is implemented in the Book service for the `/books/{isbn}/related-books` endpoint.

### Test Scenario

1. **Circuit Closed (Normal Operation)**
   ```powershell
   # Should return 200 with recommendations or 204 if none found
   curl http://<web-bff-url>/books/978-0321815736/related-books `
     -H "Authorization: Bearer <jwt-token>"
   ```

2. **Simulate Timeout (Circuit Opens)**
   - The recommendation service at http://34.195.107.7 may have variable delay
   - If it times out (>3 seconds), you'll get 504 and circuit opens

3. **Circuit Open**
   ```powershell
   # Within 60 seconds of circuit opening, should return 503 immediately
   curl http://<web-bff-url>/books/978-0321815736/related-books `
     -H "Authorization: Bearer <jwt-token>"
   ```

4. **Circuit Half-Open**
   - After 60 seconds, the next request will attempt to call the service
   - If successful, circuit closes (200/204)
   - If fails, circuit stays open (503)

## Monitoring and Debugging

### View Logs in CloudWatch

1. Go to AWS Console > CloudWatch > Log groups
2. Find log groups for your EKS cluster
3. View application logs from pods

### Common Issues

**Pods not starting:**
```powershell
kubectl describe pod <pod-name> -n bookstore-ns
```

**Database connection issues:**
- Check RDS security group allows traffic from EKS nodes
- Verify database credentials in deployment files
- Check if databases were created correctly

**Kafka connection issues:**
- Verify Kafka broker addresses
- Check network connectivity from EKS to Kafka brokers

**Email not sending:**
- Verify Gmail app password is correct
- Check CRM service logs for errors
- Ensure SMTP settings are correct

### Useful Commands

```powershell
# Get all resources in namespace
kubectl get all -n bookstore-ns

# Restart a deployment
kubectl rollout restart deployment/<deployment-name> -n bookstore-ns

# Scale a deployment
kubectl scale deployment/<deployment-name> --replicas=3 -n bookstore-ns

# Execute command in pod
kubectl exec -it <pod-name> -n bookstore-ns -- /bin/sh

# Port forward to access service locally
kubectl port-forward svc/<service-name> 8080:80 -n bookstore-ns

# Delete all resources
kubectl delete namespace bookstore-ns
```

## Cleanup

To delete all resources:

```powershell
# Delete Kubernetes resources
kubectl delete namespace bookstore-ns

# Delete CloudFormation stack (in AWS Console)
# This will delete EKS cluster, RDS, VPC, etc.
```

## Submission Checklist

- [ ] All 5 microservices deployed to EKS
- [ ] 2 replicas for Web BFF, Mobile BFF, Customer service
- [ ] 1 replica for Book service (circuit breaker state management)
- [ ] 1 replica for CRM service
- [ ] All services in `bookstore-ns` namespace
- [ ] Liveness probes configured for REST services
- [ ] Circuit breaker working with 3-second timeout
- [ ] Related books endpoint implemented
- [ ] Kafka producer in Customer service
- [ ] CRM service sending welcome emails
- [ ] Two separate databases (books_db, customers_db)
- [ ] url.txt file created with correct format
- [ ] All K8s YAML files included in submission

## url.txt Format

```
http://<web-bff-load-balancer>:80
http://<mobile-bff-load-balancer>:80
<your-andrew-id>
<your-email-address>
```

Example:
```
http://a030ae7020a204eee94ac233e7252e09-583638513.us-east-1.elb.amazonaws.com:80
http://a1e5b15950d6a40e99f92efeba3788b0-1709868825.us-east-1.elb.amazonaws.com:80
johndoe
johndoe@gmail.com
```

## Additional Resources

- [AWS EKS Documentation](https://docs.aws.amazon.com/eks/)
- [Kubernetes Documentation](https://kubernetes.io/docs/)
- [KafkaJS Documentation](https://kafka.js.org/)
- [Nodemailer Documentation](https://nodemailer.com/)
