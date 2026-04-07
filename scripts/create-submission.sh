#!/bin/bash

# Script to create submission package for Gradescope

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${GREEN}=== Creating A2 Submission Package ===${NC}\n"

# Check if url.txt exists
if [ ! -f "url.txt" ]; then
    echo -e "${RED}Error: url.txt not found${NC}"
    echo "Please create url.txt with your ALB URL"
    echo "Example: http://ALB-808421417.us-east-1.elb.amazonaws.com:80"
    exit 1
fi

# Validate url.txt format
URL=$(cat url.txt)
if [[ ! $URL =~ ^http://.*:80$ ]]; then
    echo -e "${YELLOW}Warning: url.txt format may be incorrect${NC}"
    echo "Expected format: http://ALB-DNS:80"
    echo "Current content: $URL"
    read -p "Continue anyway? (y/n) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi

# Create submission directory
echo -e "${GREEN}Creating submission directory...${NC}"
rm -rf submission
mkdir -p submission

# Copy service directories
echo -e "${GREEN}Copying service directories...${NC}"
cp -r customer-service submission/
cp -r book-service submission/
cp -r web-bff submission/
cp -r mobile-bff submission/

# Copy url.txt
cp url.txt submission/

# Remove unwanted files
echo -e "${GREEN}Cleaning up unwanted files...${NC}"

# Remove node_modules
find submission -name "node_modules" -type d -exec rm -rf {} + 2>/dev/null || true

# Remove .env files
find submission -name ".env" -type f -delete 2>/dev/null || true

# Remove log files
find submission -name "*.log" -type f -delete 2>/dev/null || true

# Remove .git directories
find submission -name ".git" -type d -exec rm -rf {} + 2>/dev/null || true

# Remove DS_Store
find submission -name ".DS_Store" -type f -delete 2>/dev/null || true

# Remove other common unwanted files
find submission -name "*.swp" -type f -delete 2>/dev/null || true
find submission -name "*.swo" -type f -delete 2>/dev/null || true
find submission -name "*~" -type f -delete 2>/dev/null || true

# Verify structure
echo -e "\n${GREEN}Verifying submission structure...${NC}"
echo "Contents of submission directory:"
ls -la submission/

echo -e "\n${GREEN}Checking required files...${NC}"
required_files=(
    "submission/url.txt"
    "submission/customer-service/server.js"
    "submission/customer-service/package.json"
    "submission/customer-service/Dockerfile"
    "submission/book-service/server.js"
    "submission/book-service/package.json"
    "submission/book-service/Dockerfile"
    "submission/web-bff/server.js"
    "submission/web-bff/package.json"
    "submission/web-bff/Dockerfile"
    "submission/mobile-bff/server.js"
    "submission/mobile-bff/package.json"
    "submission/mobile-bff/Dockerfile"
)

missing_files=0
for file in "${required_files[@]}"; do
    if [ ! -f "$file" ]; then
        echo -e "${RED}Missing: $file${NC}"
        missing_files=1
    else
        echo -e "${GREEN}✓ $file${NC}"
    fi
done

if [ $missing_files -eq 1 ]; then
    echo -e "\n${RED}Error: Some required files are missing${NC}"
    exit 1
fi

# Check for unwanted files
echo -e "\n${GREEN}Checking for unwanted files...${NC}"
if [ -d "submission/customer-service/node_modules" ] || \
   [ -d "submission/book-service/node_modules" ] || \
   [ -d "submission/web-bff/node_modules" ] || \
   [ -d "submission/mobile-bff/node_modules" ]; then
    echo -e "${RED}Error: node_modules directories found${NC}"
    exit 1
fi

if find submission -name ".env" -type f | grep -q .; then
    echo -e "${RED}Error: .env files found${NC}"
    exit 1
fi

echo -e "${GREEN}No unwanted files found${NC}"

# Create zip file
echo -e "\n${GREEN}Creating zip file...${NC}"
cd submission
zip -r ../assignment2-submission.zip . > /dev/null
cd ..

# Verify zip contents
echo -e "\n${GREEN}Verifying zip contents...${NC}"
echo "Files in zip:"
unzip -l assignment2-submission.zip | head -20

# Check zip size
size=$(du -h assignment2-submission.zip | cut -f1)
echo -e "\n${GREEN}Zip file size: $size${NC}"

# Final checks
echo -e "\n${YELLOW}=== Pre-Submission Checklist ===${NC}"
echo "Please verify the following before submitting:"
echo ""
echo "1. Database tables are cleared (TRUNCATE customers and books)"
echo "2. All services are running on AWS"
echo "3. ALB health checks are passing"
echo "4. url.txt contains the correct ALB URL"
echo "5. You've tested the endpoints with valid JWT tokens"
echo "6. X-Client-Type routing works correctly"
echo "7. Mobile BFF transforms genre and removes address fields"
echo ""

read -p "Have you verified all the above? (y/n) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo -e "${YELLOW}Please complete the checklist before submitting${NC}"
    exit 0
fi

echo -e "\n${GREEN}=== Submission package ready! ===${NC}"
echo -e "File: ${GREEN}assignment2-submission.zip${NC}"
echo -e "Size: ${GREEN}$size${NC}"
echo ""
echo "Next steps:"
echo "1. Upload assignment2-submission.zip to Gradescope"
echo "2. Wait for autograder results"
echo "3. Fix any issues and resubmit if needed"
echo ""
echo -e "${YELLOW}Good luck!${NC}"
