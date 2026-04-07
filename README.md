# Assignment A2 - Bookstore Microservices

This project implements a microservices architecture for a bookstore application with Backend for Frontend (BFF) pattern and JWT authentication.

## Architecture

The system consists of 4 microservices:

1. **Customer Service** (port 3000) - Manages customer data
2. **Book Service** (port 3000) - Manages book data and LLM integration
3. **Web BFF** (port 80) - Backend for web applications
4. **Mobile BFF** (port 80) - Backend for mobile applications (iOS/Android)

## Service Deployment

| Service | Port | EC2 Instances |
|---------|------|---------------|
| Web BFF | 80 | EC2BookstoreA, EC2BookstoreB |
| Mobile BFF | 80 | EC2BookstoreC, EC2BookstoreD |
| Customer Service | 3000 | EC2BookstoreA, EC2BookstoreD |
| Book Service | 3000 | EC2BookstoreB, EC2BookstoreC |

## Prerequisites

- AWS Academy Learner Lab access
- Docker installed locally for testing
- MySQL/MariaDB for local development
- Gemini API key (for LLM integration)

## Local Development Setup

### 1. Database Setup

```bash
# Install MySQL or MariaDB locally
# Run the init.sql script
mysql -u root -p < database/init.sql
```

### 2. Environment Variables

Create `.env` files in each service directory:

**customer-service/.env**
```
DB_HOST=localhost
DB_USER=root
DB_PASSWORD=your_password
DB_NAME=bookstore
PORT=3000
```

**book-service/.env**
```
DB_HOST=localhost
DB_USER=root
DB_PASSWORD=your_password
DB_NAME=bookstore
GEMINI_API_KEY=your_gemini_api_key
PORT=3000
```

**web-bff/.env**
```
URL_BASE_BACKEND_SERVICES=http://localhost:3000
PORT=80
```

**mobile-bff/.env**
```
URL_BASE_BACKEND_SERVICES=http://localhost:3000
PORT=80
```

### 3. Install Dependencies

```bash
cd customer-service && npm install
cd ../book-service && npm install
cd ../web-bff && npm install
cd ../mobile-bff && npm install
```

### 4. Run Services Locally

```bash
# Terminal 1 - Customer Service
cd customer-service
npm start

# Terminal 2 - Book Service
cd book-service
npm start

# Terminal 3 - Web BFF
cd web-bff
npm start

# Terminal 4 - Mobile BFF (use different port for local testing)
cd mobile-bff
PORT=8080 npm start
```

## Docker Build

Build Docker images for each service:

```bash
# Customer Service
cd customer-service
docker build -t customer-service .

# Book Service
cd ../book-service
docker build -t book-service .

# Web BFF
cd ../web-bff
docker build -t web-bff .

# Mobile BFF
cd ../mobile-bff
docker build -t mobile-bff .
```

## AWS Deployment

### 1. Setup Infrastructure

1. Login to AWS Academy Learner Lab
2. Start the lab session
3. Download CF-A2-cmu.yml from the course GitHub repo
4. Create CloudFormation stack using the template
5. Wait for stack creation to complete

### 2. Setup RDS Database

SSH to one of the EC2 instances:

```bash
# Install MariaDB client
sudo dnf install mariadb105-server -y

# Connect to RDS
mysql -h <RDS_ENDPOINT> -u admin -p

# Run the init.sql script
```

### 3. Deploy Services to EC2

For each EC2 instance, SSH and deploy the appropriate services:

**EC2BookstoreA** (Web BFF + Customer Service):
```bash
# Build and run Web BFF
docker build -t web-bff /path/to/web-bff
docker run -d -p 80:80 \
  -e "URL_BASE_BACKEND_SERVICES=http://internal-InternalALB-xxx.us-east-1.elb.amazonaws.com:3000" \
  web-bff

# Build and run Customer Service
docker build -t customer-service /path/to/customer-service
docker run -d -p 3000:3000 \
  -e "DB_HOST=<RDS_ENDPOINT>" \
  -e "DB_USER=admin" \
  -e "DB_PASSWORD=<password>" \
  -e "DB_NAME=bookstore" \
  customer-service
```

**EC2BookstoreB** (Web BFF + Book Service):
```bash
# Build and run Web BFF
docker run -d -p 80:80 \
  -e "URL_BASE_BACKEND_SERVICES=http://internal-InternalALB-xxx.us-east-1.elb.amazonaws.com:3000" \
  web-bff

# Build and run Book Service
docker run -d -p 3000:3000 \
  -e "DB_HOST=<RDS_ENDPOINT>" \
  -e "DB_USER=admin" \
  -e "DB_PASSWORD=<password>" \
  -e "DB_NAME=bookstore" \
  -e "GEMINI_API_KEY=<your_key>" \
  book-service
```

**EC2BookstoreC** (Mobile BFF + Book Service):
```bash
# Build and run Mobile BFF
docker run -d -p 80:80 \
  -e "URL_BASE_BACKEND_SERVICES=http://internal-InternalALB-xxx.us-east-1.elb.amazonaws.com:3000" \
  mobile-bff

# Build and run Book Service
docker run -d -p 3000:3000 \
  -e "DB_HOST=<RDS_ENDPOINT>" \
  -e "DB_USER=admin" \
  -e "DB_PASSWORD=<password>" \
  -e "DB_NAME=bookstore" \
  -e "GEMINI_API_KEY=<your_key>" \
  book-service
```

**EC2BookstoreD** (Mobile BFF + Customer Service):
```bash
# Build and run Mobile BFF
docker run -d -p 80:80 \
  -e "URL_BASE_BACKEND_SERVICES=http://internal-InternalALB-xxx.us-east-1.elb.amazonaws.com:3000" \
  mobile-bff

# Build and run Customer Service
docker run -d -p 3000:3000 \
  -e "DB_HOST=<RDS_ENDPOINT>" \
  -e "DB_USER=admin" \
  -e "DB_PASSWORD=<password>" \
  -e "DB_NAME=bookstore" \
  customer-service
```

## API Testing

### JWT Token

All requests to BFF services require:
1. `X-Client-Type` header: `Web`, `iOS`, or `Android`
2. `Authorization` header: `Bearer <JWT_TOKEN>`

Example JWT token (valid until future date):
```
eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJzdGFybG9yZCIsInJvbGVzIjoicGlsb3QsaGVybyxkaiIsImlzcyI6ImNtdS5lZHUiLCJleHAiOjE3NDA5MDk4MTYsInVzcm4iOiJQZXRlciBRdWlsbCIsImlhdCI6MTc0MDkwNjIxNn0.2R7inlfYKGURQl8bo3AYxhLQKXa0KDx37Zvdy95l3Y
```

You can generate new tokens at https://jwt.io with:
- Algorithm: HS256
- Payload:
  ```json
  {
    "sub": "starlord",
    "iss": "cmu.edu",
    "exp": <future_timestamp>
  }
  ```

### Example Requests

**Add Book (Web Client)**
```bash
curl -X POST http://<ALB_DNS>/books \
  -H "Content-Type: application/json" \
  -H "X-Client-Type: Web" \
  -H "Authorization: Bearer <JWT_TOKEN>" \
  -d '{
    "ISBN": "978-0136886099",
    "title": "Software Architecture in Practice",
    "Author": "Bass, L.",
    "description": "The definitive guide",
    "genre": "non-fiction",
    "price": 59.95,
    "quantity": 106
  }'
```

**Get Book (Mobile Client)**
```bash
curl http://<ALB_DNS>/books/978-0136886099 \
  -H "X-Client-Type: iOS" \
  -H "Authorization: Bearer <JWT_TOKEN>"
```

Note: Mobile response will have genre as `3` instead of `"non-fiction"`

**Add Customer**
```bash
curl -X POST http://<ALB_DNS>/customers \
  -H "Content-Type: application/json" \
  -H "X-Client-Type: Web" \
  -H "Authorization: Bearer <JWT_TOKEN>" \
  -d '{
    "userId": "starlord2002@gmail.com",
    "name": "Star Lord",
    "phone": "+14122144122",
    "address": "48 Galaxy Rd",
    "city": "Fargo",
    "state": "ND",
    "zipcode": "58102"
  }'
```

## Key Features

### BFF Pattern
- **Web BFF**: Returns full responses as-is from backend services
- **Mobile BFF**: 
  - Transforms book genre "non-fiction" → `3`
  - Removes address fields from customer responses

### JWT Authentication
- Validates `sub` claim (must be: starlord, gamora, drax, rocket, or groot)
- Validates `exp` claim (token not expired)
- Validates `iss` claim (must be: cmu.edu)
- Returns 401 for invalid/missing tokens

### Routing
- ALB routes based on `X-Client-Type` header
- Returns 400 if header is missing

## Submission

1. Clear database tables before submission
2. Create directory structure:
   ```
   submission/
   ├── customer-service/
   ├── book-service/
   ├── web-bff/
   ├── mobile-bff/
   └── url.txt
   ```
3. Add ALB URL to `url.txt`:
   ```
   http://ALB-808421417.us-east-1.elb.amazonaws.com:80
   ```
4. Zip all files and submit to Gradescope

## Troubleshooting

### Check Running Containers
```bash
docker ps
```

### View Container Logs
```bash
docker logs <container_id>
```

### Test Backend Services Directly
```bash
# From EC2 instance
curl http://localhost:3000/status
```

### Database Connection Issues
- Verify RDS security group allows connections from EC2
- Check RDS endpoint is correct
- Verify database credentials

## Notes

- Do not commit `.env` files or credentials to git
- Clear database tables before autograder submission
- Ensure all 4 services are running on correct EC2 instances
- Test with both Web and Mobile client types
- Verify JWT token expiration dates
