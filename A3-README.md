# Assignment A3: Bookstore Microservices on EKS

## Overview

This project implements a distributed bookstore system using microservices architecture, deployed on AWS EKS (Elastic Kubernetes Service). It demonstrates key distributed systems concepts including:

- **Kubernetes orchestration** with EKS
- **Circuit breaker pattern** for resilience
- **Asynchronous messaging** with Kafka
- **Database per microservice** pattern
- **BFF (Backend for Frontend)** pattern
- **Service-to-service communication**
- **JWT authentication**
- **CloudWatch monitoring**

## Architecture

### Microservices

1. **Web BFF** (2 replicas)
   - Backend for web application
   - JWT validation
   - Proxies requests to backend services
   - Port: 80

2. **Mobile BFF** (2 replicas)
   - Backend for mobile application
   - JWT validation
   - Data transformation for mobile clients
   - Port: 80

3. **Book Service** (1 replica)
   - Manages book inventory
   - Implements circuit breaker for external recommendation service
   - 3-second timeout with 60-second circuit open duration
   - Connects to books_db
   - Port: 3000

4. **Customer Service** (2 replicas)
   - Manages customer data
   - Publishes customer.evt to Kafka on registration
   - Connects to customers_db
   - Port: 3000

5. **CRM Service** (1 replica)
   - Kafka consumer
   - Sends welcome emails to new customers
   - No HTTP endpoints (async only)

### External Dependencies

- **RDS Aurora MySQL**: Two databases (books_db, customers_db)
- **Kafka Cluster**: 3 brokers for async messaging
  - 98.88.99.206:9092
  - 34.195.107.7:9092
  - 54.221.160.63:9092
- **Recommendation Service**: http://34.195.107.7 (for related books)
- **SMTP Server**: Gmail SMTP for sending emails

## Key Features

### Circuit Breaker Implementation

The Book service implements a circuit breaker for the `/books/{isbn}/related-books` endpoint:

- **Timeout**: 3 seconds
- **Circuit Open Duration**: 60 seconds
- **State Management**: Persisted to emptyDir volume
- **Behavior**:
  - Closed: Normal operation, calls external service
  - Open (first timeout): Returns 504, opens circuit
  - Open (within 60s): Returns 503 immediately
  - Half-Open (after 60s): Attempts call, closes if successful or stays open if fails

### Kafka Integration

**Producer (Customer Service)**:
- Publishes to `customer.evt` topic on customer registration
- Message format: JSON with customer details

**Consumer (CRM Service)**:
- Subscribes to `customer.evt` topic
- Sends welcome email to new customers
- Email subject: "Activate your book store account"

### Database Per Microservice

- **books_db**: Used exclusively by Book service
- **customers_db**: Used exclusively by Customer service
- Ensures loose coupling and independent scalability

## API Endpoints

### Book Endpoints (via BFF)

```
POST   /books                      - Add a book
PUT    /books/{isbn}               - Update a book
GET    /books/{isbn}               - Get book details
GET    /books/isbn/{isbn}          - Get book details (alternate)
GET    /books/{isbn}/related-books - Get related books (NEW in A3)
```

### Customer Endpoints (via BFF)

```
POST   /customers           - Register a customer
GET    /customers/{id}      - Get customer by ID
GET    /customers?userId=   - Get customer by email
```

### Status Endpoint

```
GET    /status              - Health check (all REST services)
```

## Project Structure

```
assignment2/
├── book-service/           # Book microservice
│   ├── server.js          # Circuit breaker + related books
│   ├── package.json
│   └── Dockerfile
├── customer-service/       # Customer microservice
│   ├── server.js          # Kafka producer
│   ├── package.json
│   └── Dockerfile
├── web-bff/               # Web Backend for Frontend
│   ├── server.js
│   ├── package.json
│   └── Dockerfile
├── mobile-bff/            # Mobile Backend for Frontend
│   ├── server.js
│   ├── package.json
│   └── Dockerfile
├── crm-service/           # CRM microservice (NEW)
│   ├── server.js          # Kafka consumer + email
│   ├── package.json
│   └── Dockerfile
├── k8s/                   # Kubernetes manifests
│   ├── namespace.yaml
│   ├── book-service-deployment.yaml
│   ├── customer-service-deployment.yaml
│   ├── web-bff-deployment.yaml
│   ├── mobile-bff-deployment.yaml
│   └── crm-service-deployment.yaml
├── database/              # Database schemas
│   ├── init-books.sql
│   └── init-customers.sql
├── scripts/               # Deployment scripts
│   ├── setup-eks.ps1
│   ├── build-and-push.ps1
│   ├── init-databases.ps1
│   └── generate-jwt.js
├── CF-A3-cmu.yml         # CloudFormation template
├── A3-DEPLOYMENT-GUIDE.md # Detailed deployment guide
└── url.txt               # Service URLs (generated)
```

## Technologies Used

- **Runtime**: Node.js 18
- **Framework**: Express.js
- **Database**: MySQL (RDS Aurora)
- **Container**: Docker
- **Orchestration**: Kubernetes (EKS)
- **Messaging**: Kafka (KafkaJS)
- **Email**: Nodemailer
- **Authentication**: JWT
- **Cloud**: AWS (EKS, RDS, CloudFormation, CloudWatch)
- **Monitoring**: CloudWatch, Kubernetes liveness probes

## Quick Start

### Prerequisites

- AWS CLI configured
- kubectl installed
- Docker installed
- Access to AWS Learner Lab

### Deployment Steps

1. **Create CloudFormation Stack**
   ```powershell
   # Upload CF-A3-cmu.yml to AWS CloudFormation
   # Wait for stack creation (~15-20 minutes)
   ```

2. **Initialize Databases**
   ```powershell
   cd scripts
   .\init-databases.ps1 -RdsEndpoint <endpoint> -DbUser admin -DbPassword <password>
   ```

3. **Build and Push Images**
   ```powershell
   .\build-and-push.ps1 -DockerRegistry <your-registry>
   ```

4. **Deploy to EKS**
   ```powershell
   .\setup-eks.ps1 `
     -ClusterName "bookstore-dev-BookstoreEKSCluster" `
     -DockerRegistry "<your-registry>" `
     -RdsEndpoint "<rds-endpoint>" `
     -DbUser "admin" `
     -DbPassword "<password>" `
     -SmtpUser "<your-email@gmail.com>" `
     -SmtpPassword "<app-password>" `
     -AndrewId "<your-andrew-id>"
   ```

5. **Verify Deployment**
   ```powershell
   kubectl get pods -n bookstore-ns
   kubectl get svc -n bookstore-ns
   ```

See [A3-DEPLOYMENT-GUIDE.md](A3-DEPLOYMENT-GUIDE.md) for detailed instructions.

## Configuration

### Environment Variables

**Book Service**:
- `DB_HOST`: RDS endpoint
- `DB_USER`: Database username
- `DB_PASSWORD`: Database password
- `DB_NAME`: books_db
- `RECOMMENDATION_SERVICE_URL`: http://34.195.107.7
- `STATE_DIR`: /app/state (for circuit breaker)

**Customer Service**:
- `DB_HOST`: RDS endpoint
- `DB_USER`: Database username
- `DB_PASSWORD`: Database password
- `DB_NAME`: customers_db
- `KAFKA_BROKERS`: Kafka broker list
- `KAFKA_TOPIC`: customer.evt

**CRM Service**:
- `KAFKA_BROKERS`: Kafka broker list
- `KAFKA_TOPIC`: customer.evt
- `KAFKA_GROUP_ID`: crm-service-group
- `SMTP_HOST`: smtp.gmail.com
- `SMTP_PORT`: 587
- `SMTP_USER`: Email address
- `SMTP_PASSWORD`: Gmail app password
- `ANDREW_ID`: Your Andrew ID

**BFF Services**:
- `URL_BASE_BACKEND_SERVICES`: http://book-service:3000

## Testing

### Generate JWT Token

```powershell
cd scripts
node generate-jwt.js
```

### Test Circuit Breaker

```bash
# Normal operation (circuit closed)
curl http://<web-bff-url>/books/978-0321815736/related-books \
  -H "Authorization: Bearer <token>"
# Expected: 200 with recommendations or 204

# After timeout (circuit opens)
# Expected: 504 on first timeout

# Within 60 seconds (circuit open)
# Expected: 503 immediately

# After 60 seconds (circuit half-open)
# Expected: Attempts call, 200/204 if success, 503 if fail
```

### Test Kafka + Email

```bash
# Create a customer
curl -X POST http://<web-bff-url>/customers \
  -H "Authorization: Bearer <token>" \
  -H "Content-Type: application/json" \
  -d '{
    "userId": "test@example.com",
    "name": "Test User",
    "phone": "123-456-7890",
    "address": "123 Main St",
    "city": "Pittsburgh",
    "state": "PA",
    "zipcode": "15213"
  }'

# Check email inbox for welcome message
```

## Monitoring

### View Logs

```powershell
# View pod logs
kubectl logs -f <pod-name> -n bookstore-ns

# View all pods
kubectl get pods -n bookstore-ns

# View services
kubectl get svc -n bookstore-ns
```

### CloudWatch

1. Go to AWS Console > CloudWatch > Log groups
2. Find log groups for EKS cluster
3. View application logs

## Troubleshooting

### Pods Not Starting

```powershell
kubectl describe pod <pod-name> -n bookstore-ns
kubectl logs <pod-name> -n bookstore-ns
```

### Database Connection Issues

- Verify RDS security group allows EKS traffic
- Check database credentials
- Ensure databases exist (books_db, customers_db)

### Kafka Issues

- Verify broker addresses
- Check network connectivity
- View CRM service logs

### Email Not Sending

- Verify Gmail app password
- Check CRM service logs
- Ensure SMTP settings are correct

## Cleanup

```powershell
# Delete Kubernetes resources
kubectl delete namespace bookstore-ns

# Delete CloudFormation stack (AWS Console)
# This removes EKS, RDS, VPC, etc.
```

## Submission

### Required Files

- All source code (5 microservices)
- Kubernetes YAML files
- Dockerfiles
- url.txt with service URLs
- Database initialization scripts

### url.txt Format

```
http://<web-bff-load-balancer>:80
http://<mobile-bff-load-balancer>:80
<andrew-id>
<email-address>
```

## Learning Outcomes

This assignment demonstrates:

1. **Container Orchestration**: Deploying and managing containers with Kubernetes
2. **Resilience Patterns**: Circuit breaker for fault tolerance
3. **Async Communication**: Event-driven architecture with Kafka
4. **Data Isolation**: Database per microservice pattern
5. **Cloud Infrastructure**: AWS EKS, RDS, CloudWatch
6. **Service Discovery**: Kubernetes service networking
7. **Monitoring**: Liveness probes and centralized logging
8. **Scalability**: Horizontal scaling with replicas

## References

- [AWS EKS Documentation](https://docs.aws.amazon.com/eks/)
- [Kubernetes Documentation](https://kubernetes.io/docs/)
- [Circuit Breaker Pattern](https://martinfowler.com/bliki/CircuitBreaker.html)
- [Database per Microservice](https://microservices.io/patterns/data/database-per-service.html)
- [KafkaJS](https://kafka.js.org/)

## Author

Created for CMU 17-647 Engineering Distributed Systems

## License

Academic use only
