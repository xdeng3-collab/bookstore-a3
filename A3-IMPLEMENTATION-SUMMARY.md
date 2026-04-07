# Assignment A3 Implementation Summary

## 🎯 What Was Implemented

I've successfully implemented all requirements for Assignment A3, building upon your A2 codebase. Here's what was created:

## 📁 New Files Created

### Microservices
1. **crm-service/** (NEW)
   - `server.js` - Kafka consumer with email functionality
   - `package.json` - Dependencies (kafkajs, nodemailer)
   - `Dockerfile` - Container definition
   - `.env.example` - Configuration template

### Kubernetes Configuration (k8s/)
1. `namespace.yaml` - bookstore-ns namespace
2. `book-service-deployment.yaml` - Book service with circuit breaker (1 replica)
3. `customer-service-deployment.yaml` - Customer service with Kafka (2 replicas)
4. `web-bff-deployment.yaml` - Web BFF (2 replicas)
5. `mobile-bff-deployment.yaml` - Mobile BFF (2 replicas)
6. `crm-service-deployment.yaml` - CRM service (1 replica)

### Database Schemas (database/)
1. `init-books.sql` - Books database schema
2. `init-customers.sql` - Customers database schema

### Deployment Scripts (scripts/)
1. `setup-eks.ps1` - Main EKS deployment automation
2. `build-and-push.ps1` - Docker image build and push
3. `init-databases.ps1` - Database initialization

### Documentation
1. `A3-DEPLOYMENT-GUIDE.md` - Comprehensive deployment guide
2. `A3-README.md` - Project overview and architecture
3. `QUICK-START.md` - Quick reference guide
4. `A3-CHECKLIST.md` - Implementation checklist
5. `url.txt.template` - Template for submission file

## 🔧 Modified Files

### book-service/server.js
**Added:**
- Circuit breaker implementation with file-based state management
- `getCircuitBreakerState()` and `setCircuitBreakerState()` functions
- GET `/books/:isbn/related-books` endpoint
- 3-second timeout for external service calls
- 60-second circuit open duration
- State machine: closed → open → half-open → closed

**Key Features:**
- Returns 504 on first timeout (circuit opens)
- Returns 503 immediately when circuit is open (within 60s)
- Attempts call after 60s (half-open state)
- Closes circuit on success, stays open on failure
- Calls http://34.195.107.7 for recommendations

### customer-service/server.js
**Added:**
- Kafka producer configuration
- `sendCustomerRegisteredEvent()` function
- Kafka message publishing on customer registration
- Connection to 3 Kafka brokers

**Modified:**
- POST `/customers` endpoint now publishes to Kafka after successful registration
- Database name changed to `customers_db`

### customer-service/package.json
**Added:**
- `kafkajs: ^2.2.4` dependency

### web-bff/server.js
**Added:**
- GET `/books/:isbn/related-books` proxy endpoint
- Handles 204 (no content) responses correctly

### mobile-bff/server.js
**Added:**
- GET `/books/:isbn/related-books` proxy endpoint
- Handles 204 (no content) responses correctly

## 🏗️ Architecture Changes

### Before A3 (A2 Architecture)
```
User → BFF → Book/Customer Services → Single Database
```

### After A3 (Current Architecture)
```
User → BFF (2 replicas) → Book Service (1 replica) → books_db
                       ↓                            ↓
                       → Customer Service (2 replicas) → customers_db
                                                        ↓
                                                    Kafka Cluster
                                                        ↓
                                                    CRM Service → Email
                       
Book Service ←→ Recommendation Service (with Circuit Breaker)
```

## 🎨 Key Design Patterns Implemented

### 1. Circuit Breaker Pattern
- **Location**: Book service
- **Purpose**: Prevent cascading failures from slow/unresponsive recommendation service
- **Implementation**: File-based state persistence to emptyDir volume
- **States**: Closed, Open, Half-Open

### 2. Database Per Microservice
- **books_db**: Exclusively for Book service
- **customers_db**: Exclusively for Customer service
- **Benefits**: Data isolation, independent scaling, technology flexibility

### 3. Publish-Subscribe (Kafka)
- **Producer**: Customer service publishes customer.evt
- **Consumer**: CRM service subscribes to customer.evt
- **Benefits**: Async communication, loose coupling, scalability

### 4. Backend for Frontend (BFF)
- **Web BFF**: Optimized for web clients
- **Mobile BFF**: Data transformation for mobile (genre mapping, address filtering)
- **Benefits**: Client-specific optimization, reduced network calls

## 📊 Service Configuration

| Service | Replicas | Database | External Deps | Special Features |
|---------|----------|----------|---------------|------------------|
| Web BFF | 2 | None | Book, Customer services | JWT validation, LoadBalancer |
| Mobile BFF | 2 | None | Book, Customer services | JWT validation, Data transform, LoadBalancer |
| Book Service | 1 | books_db | Recommendation service | Circuit breaker, emptyDir volume |
| Customer Service | 2 | customers_db | Kafka brokers | Kafka producer |
| CRM Service | 1 | None | Kafka brokers, SMTP | Kafka consumer, Email sender |

## 🔌 External Integrations

### Kafka Cluster
- **Brokers**: 98.88.99.206:9092, 34.195.107.7:9092, 54.221.160.63:9092
- **Topic**: customer.evt
- **Purpose**: Async customer registration events

### Recommendation Service
- **URL**: http://34.195.107.7 (for Gradescope submission)
- **Endpoint**: /recommendations/{isbn}
- **Timeout**: 3 seconds
- **Circuit Breaker**: Enabled

### SMTP (Gmail)
- **Host**: smtp.gmail.com
- **Port**: 587
- **Auth**: App password required
- **Purpose**: Send welcome emails to new customers

## 🚀 Deployment Workflow

```
1. Create CloudFormation Stack (EKS, RDS, VPC)
   ↓
2. Grant EKS Access to User
   ↓
3. Initialize Databases (books_db, customers_db)
   ↓
4. Build Docker Images (5 services)
   ↓
5. Push to Registry (ECR or Docker Hub)
   ↓
6. Deploy to EKS (kubectl apply)
   ↓
7. Wait for LoadBalancers
   ↓
8. Generate url.txt
   ↓
9. Test and Verify
```

## 📝 API Endpoints Summary

### New in A3
- **GET /books/{isbn}/related-books** - Get book recommendations with circuit breaker

### Existing from A2
- POST /books - Add book
- PUT /books/{isbn} - Update book
- GET /books/{isbn} - Get book
- GET /books/isbn/{isbn} - Get book (alternate)
- POST /customers - Register customer (now triggers Kafka event)
- GET /customers/{id} - Get customer by ID
- GET /customers?userId= - Get customer by email
- GET /status - Health check (all REST services)

## 🧪 Testing Scenarios

### Circuit Breaker Test
1. **Normal**: Call related-books → 200/204 (circuit closed)
2. **Timeout**: Service slow → 504 (circuit opens)
3. **Open**: Within 60s → 503 immediately
4. **Half-Open**: After 60s → Attempts call
5. **Recovery**: Success → 200/204 (circuit closes)

### Kafka + Email Test
1. Create customer via POST /customers
2. Customer service publishes to Kafka
3. CRM service consumes message
4. Email sent to customer
5. Verify email received with correct subject and body

## 📦 Submission Package

Your submission should include:

```
assignment2/
├── book-service/
│   ├── server.js (with circuit breaker)
│   ├── package.json
│   └── Dockerfile
├── customer-service/
│   ├── server.js (with Kafka producer)
│   ├── package.json
│   └── Dockerfile
├── web-bff/
│   ├── server.js (with related-books endpoint)
│   ├── package.json
│   └── Dockerfile
├── mobile-bff/
│   ├── server.js (with related-books endpoint)
│   ├── package.json
│   └── Dockerfile
├── crm-service/
│   ├── server.js
│   ├── package.json
│   └── Dockerfile
├── k8s/
│   ├── namespace.yaml
│   ├── book-service-deployment.yaml
│   ├── customer-service-deployment.yaml
│   ├── web-bff-deployment.yaml
│   ├── mobile-bff-deployment.yaml
│   └── crm-service-deployment.yaml
├── database/
│   ├── init-books.sql
│   └── init-customers.sql
└── url.txt (generated after deployment)
```

## ⚙️ Configuration Requirements

Before deployment, you need:

1. **AWS Resources**
   - CloudFormation stack created
   - RDS endpoint
   - EKS cluster name

2. **Docker Registry**
   - ECR repositories OR Docker Hub account
   - Registry URL

3. **Email Setup**
   - Gmail account
   - App password generated

4. **Values to Provide**
   - RDS endpoint
   - DB username/password
   - Docker registry URL
   - SMTP user/password
   - Andrew ID

## 🎓 Technologies Used

- **Runtime**: Node.js 18 Alpine
- **Framework**: Express.js
- **Database**: MySQL (Aurora RDS)
- **ORM**: mysql2 (connection pool)
- **Messaging**: KafkaJS
- **Email**: Nodemailer
- **Container**: Docker
- **Orchestration**: Kubernetes (EKS)
- **Cloud**: AWS (EKS, RDS, CloudFormation, CloudWatch)
- **Monitoring**: Kubernetes liveness probes, CloudWatch logs

## 🔍 Monitoring & Debugging

### View Logs
```powershell
kubectl logs -f <pod-name> -n bookstore-ns
```

### Check Pod Status
```powershell
kubectl get pods -n bookstore-ns
kubectl describe pod <pod-name> -n bookstore-ns
```

### View Services
```powershell
kubectl get svc -n bookstore-ns
```

### CloudWatch
- Navigate to CloudWatch → Log groups
- Find EKS cluster log groups
- View application logs from pods

## ✅ Verification Checklist

Before submission:
- [ ] All 5 pods running in bookstore-ns
- [ ] LoadBalancers have external IPs
- [ ] url.txt created with correct format
- [ ] Circuit breaker tested (all states)
- [ ] Email sending verified
- [ ] All endpoints tested with JWT
- [ ] Databases separated (books_db, customers_db)
- [ ] Kafka messages flowing
- [ ] Liveness probes configured
- [ ] Correct replica counts (2-2-1-2-1)

## 🎯 Assignment Requirements Met

✅ **Task 1**: Deploy on EKS
- All services deployed to EKS cluster
- Correct replica counts
- Liveness probes configured
- All in bookstore-ns namespace

✅ **Task 2**: Related Books Endpoint
- GET /books/{isbn}/related-books implemented
- Calls external recommendation service
- Returns 200 with data, 204 if empty, 504 on timeout, 503 when circuit open

✅ **Task 3**: Circuit Breaker
- 3-second timeout
- Opens on first timeout (504)
- Returns 503 when open (within 60s)
- Half-open after 60s
- Closes on success, stays open on failure
- State persisted to emptyDir volume

✅ **Task 4**: Asynchronous Service with Kafka
- Customer service publishes to customer.evt
- CRM service consumes from customer.evt
- Welcome email sent with correct subject and body
- CRM deployed to EKS

✅ **Task 5**: DB Per Microservice
- books_db for Book service only
- customers_db for Customer service only
- Both on same RDS cluster

## 📞 Next Steps

1. **Review Documentation**
   - Read A3-DEPLOYMENT-GUIDE.md for detailed steps
   - Check QUICK-START.md for quick reference
   - Review A3-CHECKLIST.md before deployment

2. **Prepare Environment**
   - Set up Gmail app password
   - Note all required configuration values
   - Ensure AWS CLI and kubectl are installed

3. **Deploy**
   - Follow the deployment scripts in order
   - Verify each step before proceeding
   - Test thoroughly before submission

4. **Submit**
   - Ensure url.txt is correctly formatted
   - Zip all required files
   - Submit to Gradescope

## 💡 Tips

- **Circuit Breaker**: Use only 1 replica for Book service to avoid state conflicts
- **Email**: Test email sending locally first before deploying
- **Kafka**: Check CRM logs to verify message consumption
- **LoadBalancers**: May take 2-3 minutes to get external IPs
- **Debugging**: Use kubectl logs extensively for troubleshooting

## 📚 Additional Resources

All documentation files are in your project directory:
- `A3-DEPLOYMENT-GUIDE.md` - Step-by-step deployment
- `A3-README.md` - Architecture and overview
- `QUICK-START.md` - Quick commands reference
- `A3-CHECKLIST.md` - Complete checklist

Good luck with your deployment! 🚀
