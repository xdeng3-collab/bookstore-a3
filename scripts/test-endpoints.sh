#!/bin/bash

# Script to test all endpoints

set -e

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Configuration
BASE_URL="${BASE_URL:-http://localhost:8080}"
JWT_TOKEN="${JWT_TOKEN:-eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJzdGFybG9yZCIsImlzcyI6ImNtdS5lZHUiLCJleHAiOjE4MDAwMDAwMDB9.placeholder}"

echo -e "${GREEN}=== Testing A2 Bookstore Endpoints ===${NC}\n"
echo "Base URL: $BASE_URL"
echo ""

# Test counter
total_tests=0
passed_tests=0
failed_tests=0

# Test function
test_endpoint() {
    local name=$1
    local method=$2
    local endpoint=$3
    local headers=$4
    local data=$5
    local expected_status=$6
    
    total_tests=$((total_tests + 1))
    
    echo -e "${YELLOW}Test $total_tests: $name${NC}"
    
    if [ -z "$data" ]; then
        response=$(curl -s -w "\n%{http_code}" -X $method "$BASE_URL$endpoint" $headers)
    else
        response=$(curl -s -w "\n%{http_code}" -X $method "$BASE_URL$endpoint" $headers -d "$data")
    fi
    
    status=$(echo "$response" | tail -n1)
    body=$(echo "$response" | sed '$d')
    
    if [ "$status" = "$expected_status" ]; then
        echo -e "${GREEN}✓ PASSED${NC} (Status: $status)"
        passed_tests=$((passed_tests + 1))
    else
        echo -e "${RED}✗ FAILED${NC} (Expected: $expected_status, Got: $status)"
        echo "Response: $body"
        failed_tests=$((failed_tests + 1))
    fi
    echo ""
}

# Status endpoint
echo -e "${GREEN}=== Testing Status Endpoint ===${NC}\n"
test_endpoint \
    "GET /status" \
    "GET" \
    "/status" \
    "" \
    "" \
    "200"

# Book endpoints - Web client
echo -e "${GREEN}=== Testing Book Endpoints (Web Client) ===${NC}\n"

test_endpoint \
    "POST /books (Web) - Add book" \
    "POST" \
    "/books" \
    "-H 'Content-Type: application/json' -H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    '{"ISBN":"978-0136886099","title":"Software Architecture in Practice","Author":"Bass, L.","description":"The definitive guide","genre":"non-fiction","price":59.95,"quantity":106}' \
    "201"

test_endpoint \
    "GET /books/{ISBN} (Web)" \
    "GET" \
    "/books/978-0136886099" \
    "-H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    "" \
    "200"

test_endpoint \
    "GET /books/isbn/{ISBN} (Web)" \
    "GET" \
    "/books/isbn/978-0136886099" \
    "-H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    "" \
    "200"

test_endpoint \
    "PUT /books/{ISBN} (Web) - Update book" \
    "PUT" \
    "/books/978-0136886099" \
    "-H 'Content-Type: application/json' -H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    '{"ISBN":"978-0136886099","title":"Software Architecture in Practice","Author":"Bass, L.","description":"The definitive guide","genre":"non-fiction","price":59.95,"quantity":99}' \
    "200"

# Book endpoints - Mobile client
echo -e "${GREEN}=== Testing Book Endpoints (Mobile Client) ===${NC}\n"

test_endpoint \
    "POST /books (iOS) - Add book" \
    "POST" \
    "/books" \
    "-H 'Content-Type: application/json' -H 'X-Client-Type: iOS' -H 'Authorization: Bearer $JWT_TOKEN'" \
    '{"ISBN":"978-0134685991","title":"Effective Java","Author":"Joshua Bloch","description":"Best practices","genre":"non-fiction","price":49.99,"quantity":50}' \
    "201"

test_endpoint \
    "GET /books/{ISBN} (iOS) - Should transform genre" \
    "GET" \
    "/books/978-0134685991" \
    "-H 'X-Client-Type: iOS' -H 'Authorization: Bearer $JWT_TOKEN'" \
    "" \
    "200"

test_endpoint \
    "GET /books/{ISBN} (Android) - Should transform genre" \
    "GET" \
    "/books/978-0134685991" \
    "-H 'X-Client-Type: Android' -H 'Authorization: Bearer $JWT_TOKEN'" \
    "" \
    "200"

# Customer endpoints - Web client
echo -e "${GREEN}=== Testing Customer Endpoints (Web Client) ===${NC}\n"

test_endpoint \
    "POST /customers (Web) - Add customer" \
    "POST" \
    "/customers" \
    "-H 'Content-Type: application/json' -H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    '{"userId":"starlord2002@gmail.com","name":"Star Lord","phone":"+14122144122","address":"48 Galaxy Rd","address2":"suite 4","city":"Fargo","state":"ND","zipcode":"58102"}' \
    "201"

test_endpoint \
    "GET /customers/{id} (Web)" \
    "GET" \
    "/customers/1" \
    "-H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    "" \
    "200"

test_endpoint \
    "GET /customers?userId={email} (Web)" \
    "GET" \
    "/customers?userId=starlord2002@gmail.com" \
    "-H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    "" \
    "200"

# Customer endpoints - Mobile client
echo -e "${GREEN}=== Testing Customer Endpoints (Mobile Client) ===${NC}\n"

test_endpoint \
    "POST /customers (iOS) - Add customer" \
    "POST" \
    "/customers" \
    "-H 'Content-Type: application/json' -H 'X-Client-Type: iOS' -H 'Authorization: Bearer $JWT_TOKEN'" \
    '{"userId":"gamora@guardians.com","name":"Gamora","phone":"+14155551234","address":"100 Hero Lane","city":"San Francisco","state":"CA","zipcode":"94102"}' \
    "201"

test_endpoint \
    "GET /customers/{id} (iOS) - Should remove address fields" \
    "GET" \
    "/customers/2" \
    "-H 'X-Client-Type: iOS' -H 'Authorization: Bearer $JWT_TOKEN'" \
    "" \
    "200"

test_endpoint \
    "GET /customers?userId={email} (Android) - Should remove address fields" \
    "GET" \
    "/customers?userId=gamora@guardians.com" \
    "-H 'X-Client-Type: Android' -H 'Authorization: Bearer $JWT_TOKEN'" \
    "" \
    "200"

# Error cases
echo -e "${GREEN}=== Testing Error Cases ===${NC}\n"

test_endpoint \
    "Missing X-Client-Type header" \
    "GET" \
    "/books/978-0136886099" \
    "-H 'Authorization: Bearer $JWT_TOKEN'" \
    "" \
    "400"

test_endpoint \
    "Missing Authorization header" \
    "GET" \
    "/books/978-0136886099" \
    "-H 'X-Client-Type: Web'" \
    "" \
    "401"

test_endpoint \
    "Book not found" \
    "GET" \
    "/books/999-9999999999" \
    "-H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    "" \
    "404"

test_endpoint \
    "Customer not found" \
    "GET" \
    "/customers/99999" \
    "-H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    "" \
    "404"

test_endpoint \
    "Duplicate ISBN" \
    "POST" \
    "/books" \
    "-H 'Content-Type: application/json' -H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    '{"ISBN":"978-0136886099","title":"Duplicate","Author":"Test","description":"Test","genre":"fiction","price":29.99,"quantity":10}' \
    "422"

test_endpoint \
    "Duplicate userId" \
    "POST" \
    "/customers" \
    "-H 'Content-Type: application/json' -H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    '{"userId":"starlord2002@gmail.com","name":"Duplicate","phone":"+14155559999","address":"123 Test","city":"Test","state":"CA","zipcode":"12345"}' \
    "422"

test_endpoint \
    "Invalid email" \
    "POST" \
    "/customers" \
    "-H 'Content-Type: application/json' -H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    '{"userId":"not-an-email","name":"Test","phone":"+14155559999","address":"123 Test","city":"Test","state":"CA","zipcode":"12345"}' \
    "400"

test_endpoint \
    "Invalid state" \
    "POST" \
    "/customers" \
    "-H 'Content-Type: application/json' -H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    '{"userId":"test@example.com","name":"Test","phone":"+14155559999","address":"123 Test","city":"Test","state":"XX","zipcode":"12345"}' \
    "400"

test_endpoint \
    "Missing required fields" \
    "POST" \
    "/books" \
    "-H 'Content-Type: application/json' -H 'X-Client-Type: Web' -H 'Authorization: Bearer $JWT_TOKEN'" \
    '{"ISBN":"978-1234567890","title":"Incomplete"}' \
    "400"

# Summary
echo -e "${GREEN}=== Test Summary ===${NC}\n"
echo "Total tests: $total_tests"
echo -e "${GREEN}Passed: $passed_tests${NC}"
echo -e "${RED}Failed: $failed_tests${NC}"
echo ""

if [ $failed_tests -eq 0 ]; then
    echo -e "${GREEN}All tests passed! ✓${NC}"
    exit 0
else
    echo -e "${RED}Some tests failed. Please review the output above.${NC}"
    exit 1
fi
