-- Create books database
CREATE DATABASE IF NOT EXISTS books_db;
USE books_db;

-- Create books table
CREATE TABLE IF NOT EXISTS books (
  ISBN VARCHAR(50) PRIMARY KEY,
  title VARCHAR(255) NOT NULL,
  Author VARCHAR(255) NOT NULL,
  description TEXT NOT NULL,
  genre VARCHAR(100) NOT NULL,
  price DECIMAL(10, 2) NOT NULL,
  quantity INT NOT NULL,
  summary TEXT,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
