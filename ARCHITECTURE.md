# A2 Architecture Documentation

## System Overview

This document describes the architecture of the A2 Bookstore microservices system, implementing the Backend for Frontend (BFF) pattern with JWT authentication.

## Architecture Patterns

### 1. Backend for Frontend (BFF)

The system implements two BFF services:
- **Web BFF**: Optimized for web browser clients
- **Mobile BFF**: Optimized for iOS and Android mobile apps

Each BFF:
- Handles client-specific authentication and authorization
- Transforms responses to match client requirements
- Aggregates backend service calls
- Provides a simplified API for frontend applications

### 2. Microservices Architecture

The system is decomposed into independent microservices following the Single Responsibility Principle (SRP):
- **Customer Service**: Manages customer data and operations
- **Book Service**: Manages book catalog and LLM integration

Benefits:
- Independent scaling
- Technology flexibility
- Fault isolation
- Easier maintenance

### 3. Service Mesh (Simplified)

Services communicate through internal load balancers:
- BFF services → Internal ALB → Backend services
- Enables service discovery and load distribution
- Provides health checking and failover

## Component Architecture

### BFF Layer (Port 80)

#### Web BFF
**Responsibilities:**
- JWT token validation
- Request routing to backend services
- Pass-through response formatting (no transformation)
- Error handling and status code mapping

**Endpoints:**
- All `/books/*` endpoints
- All `/customers/*` endpoints
- `/status` health check

**Transformations:**
- None (returns backend responses as-is)

#### Mobile BFF
**Responsibilities:**
- JWT token validation
- Request routing to backend services
- Mobile-specific response transformations
- Error handling and status code mapping

**Endpoints:**
- All `/books/*` endpoints
- All `/customers/*` endpoints
- `/status` health check

**Transformations:**
- Books: `genre: "non-fiction"` → `genre: 3`
- Customers: Remove address fields (address, address2, city, state, zipcode)

### Backend Services Layer (Port 3000)

#### Customer Service
**Responsibilities:**
- Customer CRUD operations
- Email validation
- US state validation
- Database persistence

**Database Schema:**
```sql
customers (
  id INT AUTO_INCREMENT PRIMARY KEY,
  userId VARCHAR(255) UNIQUE NOT NULL,
  name VARCHAR(255) NOT NULL,
  phone VARCHAR(50) NOT NULL,
  address VARCHAR(255) NOT NULL,
  address2 VARCHAR(255),
  city VARCHAR(100) NOT NULL,
  state VARCHAR(2) NOT NULL,
  zipcode VARCHAR(20) NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
)
```

**Endpoints:**
- `POST /customers` - Create customer
- `GET /customers/{id}` - Get by numeric ID
- `GET /customers?userId={email}` - Get by email
- `GET /status` - Health check

#### Book Service
**Responsibilities:**
- Book CRUD operations
- Price validation
- LLM integration (async)
- Database persistence

**Database Schema:**
```sql
books (
  ISBN VARCHAR(50) PRIMARY KEY,
  title VARCHAR(255) NOT NULL,
  Author VARCHAR(255) NOT NULL,
  description TEXT NOT NULL,
  genre VARCHAR(100) NOT NULL,
  price DECIMAL(10, 2) NOT NULL,
  quantity INT NOT NULL,
  summary TEXT,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
)
```

**Endpoints:**
- `POST /books` - Create book (triggers async LLM call)
- `PUT /books/{ISBN}` - Update book
- `GET /books/{ISBN}` - Get book
- `GET /books/isbn/{ISBN}` - Get book (alternative)
- `GET /status` - Health check

**LLM Integration:**
- Asynchronous call to Gemini API
- Generates 500-word book summary
- Updates database after generation
- Non-blocking (doesn't delay POST response)

### Data Layer

#### RDS MySQL Cluster
- Aurora MySQL engine
- 2-instance cluster (primary + replica)
- Provides high availability
- Automatic failover

## Deployment Architecture

### EC2 Instance Allocation

| Instance | Services | Ports |
|----------|----------|-------|
| EC2BookstoreA | Web BFF<br>Customer Service | 80<br>3000 |
| EC2BookstoreB | Web BFF<br>Book Service | 80<br>3000 |
| EC2BookstoreC | Mobile BFF<br>Book Service | 80<br>3000 |
| EC2BookstoreD | Mobile BFF<br>Customer Service | 80<br>3000 |

### Load Balancer Configuration

#### External ALB (Internet-facing)
**Purpose:** Routes client requests to appropriate BFF services

**Routing Rules:**
1. `X-Client-Type: Web` → Web BFF target group (EC2A, EC2B)
2. `X-Client-Type: iOS` → Mobile BFF target group (EC2C, EC2D)
3. `X-Client-Type: Android` → Mobile BFF target group (EC2C, EC2D)
4. No header → Return 400 error

**Target Groups:**
- Web BFF: EC2BookstoreA:80, EC2BookstoreB:80
- Mobile BFF: EC2BookstoreC:80, EC2BookstoreD:80

#### Internal ALB
**Purpose:** Routes BFF requests to backend services

**Target Groups:**
- Customer Service: EC2BookstoreA:3000, EC2BookstoreD:3000
- Book Service: EC2BookstoreB:3000, EC2BookstoreC:3000

**Note:** BFFs use internal ALB DNS to reach backend services

### Network Architecture

```
Internet
    ↓
Internet Gateway
    ↓
External ALB (Public Subnet)
    ↓
┌─────────────────┬─────────────────┐
│   Web BFF       │   Mobile BFF    │
│ (EC2A, EC2B)    │ (EC2C, EC2D)    │
└─────────────────┴─────────────────┘
    ↓
Internal ALB (Private Subnet)
    ↓
┌─────────────────┬─────────────────┐
│ Customer Service│  Book Service   │
│ (EC2A, EC2D)    │ (EC2B, EC2C)    │
└─────────────────┴─────────────────┘
    ↓
RDS Cluster (DB Subnet)
```

## Security Architecture

### Authentication & Authorization

#### JWT Token Validation
**Algorithm:** HS256 (HMAC with SHA-256)

**Required Claims:**
- `sub`: Subject (user ID) - must be one of: starlord, gamora, drax, rocket, groot
- `iss`: Issuer - must be "cmu.edu"
- `exp`: Expiration - must be in the future (Unix timestamp)

**Validation Flow:**
1. Extract token from `Authorization: Bearer <token>` header
2. Decode JWT (Base64URL decode payload)
3. Parse JSON payload
4. Validate all required claims
5. Return 401 if validation fails

**Security Considerations:**
- Tokens are validated at BFF layer only
- Backend services trust BFF (no re-validation)
- No token refresh mechanism (simplified for assignment)
- No user session management

### Network Security

**Security Groups:**
- External ALB: Allow inbound HTTP (80) from internet
- EC2 Instances: Allow inbound from ALB security groups
- Internal ALB: Allow inbound from EC2 instances
- RDS: Allow inbound MySQL (3306) from EC2 instances

**Best Practices (Not Implemented - Out of Scope):**
- TLS/HTTPS encryption
- API rate limiting
- DDoS protection
- WAF rules
- Secrets management (AWS Secrets Manager)

## Data Flow

### Request Flow Example: Add Book (Web Client)

```
1. Client → External ALB
   POST /books
   Headers: X-Client-Type: Web, Authorization: Bearer <token>
   Body: Book data

2. External ALB → Web BFF (EC2A or EC2B)
   Routes based on X-Client-Type header

3. Web BFF
   - Validates JWT token
   - Extracts and validates claims
   - If valid, forwards to backend

4. Web BFF → Internal ALB
   POST /books
   Body: Book data (unchanged)

5. Internal ALB → Book Service (EC2B or EC2C)
   Routes to available instance

6. Book Service
   - Validates input
   - Checks for duplicate ISBN
   - Inserts into database
   - Triggers async LLM call (non-blocking)
   - Returns 201 with book data

7. Book Service → Web BFF
   Response: 201, Location header, book data

8. Web BFF → External ALB → Client
   Response: 201, Location header, book data (unchanged)

9. Background: Book Service → Gemini API
   - Generates summary
   - Updates database
```

### Request Flow Example: Get Customer (Mobile Client)

```
1. Client → External ALB
   GET /customers/123
   Headers: X-Client-Type: iOS, Authorization: Bearer <token>

2. External ALB → Mobile BFF (EC2C or EC2D)
   Routes based on X-Client-Type header

3. Mobile BFF
   - Validates JWT token
   - Forwards to backend

4. Mobile BFF → Internal ALB → Customer Service
   GET /customers/123

5. Customer Service
   - Queries database
   - Returns full customer data

6. Customer Service → Mobile BFF
   Response: {id, userId, name, phone, address, address2, city, state, zipcode}

7. Mobile BFF
   - Transforms response
   - Removes: address, address2, city, state, zipcode
   - Keeps: id, userId, name, phone

8. Mobile BFF → External ALB → Client
   Response: {id, userId, name, phone}
```

## Scalability Considerations

### Horizontal Scaling
- Each service can scale independently
- Add more EC2 instances to target groups
- ALB automatically distributes load

### Vertical Scaling
- Increase EC2 instance size for more resources
- Scale RDS instance class for database performance

### Bottlenecks
- Database connections (connection pooling mitigates)
- LLM API rate limits (async processing helps)
- ALB connection limits (AWS managed)

## Reliability & Fault Tolerance

### High Availability
- Multiple instances of each service (2 replicas)
- ALB health checks detect failures
- Automatic failover to healthy instances
- RDS cluster with automatic failover

### Health Checks
- Each service exposes `/status` endpoint
- ALB monitors health every 30 seconds
- Unhealthy instances removed from rotation

### Error Handling
- Proper HTTP status codes
- Graceful degradation
- Database connection retry logic
- Timeout handling for external APIs

## Performance Optimizations

### Database
- Connection pooling (10 connections per service)
- Indexed primary keys (ISBN, customer ID)
- Unique index on userId for fast lookups

### LLM Integration
- Asynchronous processing
- Non-blocking POST response
- Summary populated in background

### Caching (Not Implemented)
- Could add Redis for frequently accessed data
- Cache book summaries after generation
- Cache customer lookups

## Monitoring & Observability

### Logging
- Console logs for debugging
- Container stdout/stderr captured by Docker
- Can view with `docker logs <container>`

### Metrics (Available via AWS)
- ALB request count and latency
- Target health status
- EC2 CPU and memory utilization
- RDS connections and query performance

### Tracing (Not Implemented)
- Could add distributed tracing (X-Ray)
- Track requests across services
- Identify performance bottlenecks

## Technology Stack

### Runtime
- **Node.js 23.9.0**: JavaScript runtime
- **Express 4.18.2**: Web framework
- **MySQL 8.0**: Relational database

### Libraries
- **mysql2**: MySQL client with promises
- **axios**: HTTP client for service-to-service calls
- **dotenv**: Environment variable management

### Infrastructure
- **Docker**: Containerization
- **AWS EC2**: Compute instances
- **AWS ALB**: Load balancing
- **AWS RDS Aurora**: Managed database
- **AWS CloudFormation**: Infrastructure as code

### External Services
- **Google Gemini API**: LLM for book summaries

## Design Decisions

### Why BFF Pattern?
- Different clients have different data needs
- Mobile apps need smaller payloads (remove address fields)
- Mobile apps use numeric codes for enums (genre transformation)
- Centralized authentication at BFF layer
- Backend services remain client-agnostic

### Why Microservices?
- Books and Customers are separate business domains
- Different scaling requirements
- Independent deployment and updates
- Fault isolation

### Why Async LLM Calls?
- LLM API can be slow (seconds)
- Don't want to block book creation
- Summary not needed immediately
- Better user experience (fast response)

### Why JWT at BFF Only?
- Reduces complexity in backend services
- BFF acts as security gateway
- Backend services trust BFF
- Simpler to implement and maintain

## Future Enhancements

### Short Term
- Add HTTPS/TLS encryption
- Implement proper secrets management
- Add request logging and monitoring
- Implement rate limiting

### Medium Term
- Add caching layer (Redis)
- Implement distributed tracing
- Add API versioning
- Implement circuit breakers

### Long Term
- Event-driven architecture (SQS/SNS)
- CQRS pattern for read/write separation
- GraphQL API for flexible queries
- Service mesh (Istio/App Mesh)
