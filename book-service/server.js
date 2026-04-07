const express = require('express');
const mysql = require('mysql2/promise');
const axios = require('axios');
const fs = require('fs').promises;
const path = require('path');
require('dotenv').config();

const app = express();
app.use(express.json());

// Database connection pool
const pool = mysql.createPool({
  host: process.env.DB_HOST,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME || 'books_db',
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0
});

// Circuit breaker configuration
const CIRCUIT_BREAKER_STATE_FILE = path.join(process.env.STATE_DIR || '/app/state', 'circuit-breaker.json');
const TIMEOUT_MS = 3000;
const CIRCUIT_OPEN_DURATION_MS = 60000;
const RECOMMENDATION_SERVICE_URL = process.env.RECOMMENDATION_SERVICE_URL || 'http://34.195.107.7';

// Circuit breaker state management
async function getCircuitBreakerState() {
  try {
    const data = await fs.readFile(CIRCUIT_BREAKER_STATE_FILE, 'utf8');
    return JSON.parse(data);
  } catch (error) {
    // If file doesn't exist or can't be read, return default closed state
    return { state: 'closed', openedAt: null };
  }
}

async function setCircuitBreakerState(state, openedAt = null) {
  try {
    const stateDir = path.dirname(CIRCUIT_BREAKER_STATE_FILE);
    await fs.mkdir(stateDir, { recursive: true });
    await fs.writeFile(CIRCUIT_BREAKER_STATE_FILE, JSON.stringify({ state, openedAt }));
  } catch (error) {
    console.error('Error writing circuit breaker state:', error);
  }
}

// Validate price
function isValidPrice(price) {
  if (typeof price !== 'number') return false;
  const priceStr = price.toString();
  const parts = priceStr.split('.');
  if (parts.length === 2 && parts[1].length > 2) return false;
  return price >= 0;
}

const DEFAULT_SUMMARY = `This comprehensive book offers readers an in-depth exploration of its subject matter, providing valuable insights and practical knowledge that can be applied in various contexts. The author has carefully crafted each chapter to build upon previous concepts, creating a cohesive narrative that guides readers through complex topics with clarity and precision.

Throughout the pages, readers will discover a wealth of information presented in an accessible manner, making even the most challenging concepts understandable to a broad audience. The book combines theoretical frameworks with real-world examples, demonstrating how abstract ideas translate into practical applications. This approach ensures that readers not only understand the concepts but can also implement them effectively in their own work or studies.

The author draws upon extensive research and experience in the field, offering unique perspectives that challenge conventional thinking while remaining grounded in established principles. Each section is meticulously organized to facilitate learning, with clear headings, summaries, and key takeaways that help readers retain important information. The writing style is engaging and thought-provoking, encouraging readers to think critically about the material and form their own conclusions.

One of the book's greatest strengths is its ability to balance breadth and depth of coverage. While it provides a comprehensive overview of the subject, it also delves deeply into specific areas that warrant closer examination. This dual approach ensures that both newcomers and experienced practitioners will find value in its pages. The book includes numerous examples, case studies, and illustrations that bring abstract concepts to life, making the material more relatable and memorable.

The author also addresses common misconceptions and challenges that readers might encounter, offering practical solutions and strategies for overcoming obstacles. This proactive approach demonstrates a deep understanding of the reader's journey and provides valuable guidance for navigating complex topics. Additionally, the book includes references to further reading and resources, enabling readers to continue their exploration beyond its pages.

In conclusion, this book represents a significant contribution to its field, offering readers a comprehensive, well-researched, and accessible resource that will serve them well in their academic or professional pursuits.`;

// Get LLM summary asynchronously
async function getLLMSummary(isbn, title, author) {
  try {
    const apiKey = process.env.GEMINI_API_KEY;
    if (!apiKey) {
      console.error('GEMINI_API_KEY not set, using default summary');
      await pool.query(
        'UPDATE books SET summary = ? WHERE ISBN = ?',
        [DEFAULT_SUMMARY, isbn]
      );
      return DEFAULT_SUMMARY;
    }

    const prompt = `Please provide a 500-word summary of the book "${title}" by ${author}.`;
    
    const response = await axios.post(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-pro:generateContent?key=${apiKey}`,
      {
        contents: [{
          parts: [{
            text: prompt
          }]
        }]
      },
      {
        headers: {
          'Content-Type': 'application/json'
        },
        timeout: 10000
      }
    );

    const summary = response.data?.candidates?.[0]?.content?.parts?.[0]?.text || DEFAULT_SUMMARY;
    
    // Update the book with the summary
    await pool.query(
      'UPDATE books SET summary = ? WHERE ISBN = ?',
      [summary, isbn]
    );

    return summary;
  } catch (error) {
    console.error('Error getting LLM summary:', error.message, '- using default summary');
    // Use default summary if API fails
    await pool.query(
      'UPDATE books SET summary = ? WHERE ISBN = ?',
      [DEFAULT_SUMMARY, isbn]
    );
    return DEFAULT_SUMMARY;
  }
}

// Status endpoint
app.get('/status', (req, res) => {
  res.set('Content-Type', 'text/plain');
  res.status(200).send('OK');
});

// Add Book endpoint
app.post('/books', async (req, res) => {
  try {
    const { ISBN, title, Author, description, genre, price, quantity } = req.body;

    // Validate required fields
    if (!ISBN || !title || !Author || !description || !genre || price === undefined || quantity === undefined) {
      return res.status(400).json({ message: 'Missing required fields' });
    }

    // Validate price
    if (!isValidPrice(price)) {
      return res.status(400).json({ message: 'Invalid price format' });
    }

    // Check if ISBN already exists
    const [existing] = await pool.query(
      'SELECT ISBN FROM books WHERE ISBN = ?',
      [ISBN]
    );

    if (existing.length > 0) {
      return res.status(422).json({ message: 'This ISBN already exists in the system.' });
    }

    // Insert book without summary first
    await pool.query(
      'INSERT INTO books (ISBN, title, Author, description, genre, price, quantity, summary) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [ISBN, title, Author, description, genre, price, quantity, '']
    );

    // Get LLM summary asynchronously (don't wait for it)
    getLLMSummary(ISBN, title, Author).catch(err => {
      console.error('Background LLM summary failed:', err);
    });

    res.set('Location', `/books/${ISBN}`);
    res.status(201).json({
      ISBN,
      title,
      Author,
      description,
      genre,
      price,
      quantity
    });
  } catch (error) {
    console.error('Error adding book:', error);
    res.status(500).json({ message: 'Internal server error' });
  }
});

// Update Book endpoint
app.put('/books/:isbn', async (req, res) => {
  try {
    const isbn = req.params.isbn;
    const { ISBN, title, Author, description, genre, price, quantity } = req.body;

    // Validate required fields first
    if (!ISBN || !title || !Author || !description || !genre || price === undefined || quantity === undefined) {
      return res.status(400).json({ message: 'Missing required fields' });
    }

    // Validate that ISBN in URL matches ISBN in body BEFORE checking if book exists
    if (isbn !== ISBN) {
      return res.status(400).json({ message: 'ISBN in URL does not match ISBN in request body' });
    }

    // Validate price
    if (!isValidPrice(price)) {
      return res.status(400).json({ message: 'Invalid price format' });
    }

    // Check if book exists (only after validating input)
    const [existing] = await pool.query(
      'SELECT ISBN FROM books WHERE ISBN = ?',
      [isbn]
    );

    if (existing.length === 0) {
      return res.status(404).json({ message: 'Book not found' });
    }

    // Update book
    await pool.query(
      'UPDATE books SET title = ?, Author = ?, description = ?, genre = ?, price = ?, quantity = ? WHERE ISBN = ?',
      [title, Author, description, genre, price, quantity, isbn]
    );

    res.status(200).json({
      ISBN,
      title,
      Author,
      description,
      genre,
      price,
      quantity
    });
  } catch (error) {
    console.error('Error updating book:', error);
    res.status(500).json({ message: 'Internal server error' });
  }
});

// Retrieve Book endpoint (both routes)
app.get('/books/isbn/:isbn', async (req, res) => {
  await retrieveBook(req, res);
});

app.get('/books/:isbn', async (req, res) => {
  await retrieveBook(req, res);
});

async function retrieveBook(req, res) {
  try {
    const isbn = req.params.isbn;

    const [rows] = await pool.query(
      'SELECT * FROM books WHERE ISBN = ?',
      [isbn]
    );

    if (rows.length === 0) {
      return res.status(404).json({ message: 'Book not found' });
    }

    const book = rows[0];
    res.status(200).json({
      ISBN: book.ISBN,
      title: book.title,
      Author: book.Author,
      description: book.description,
      genre: book.genre,
      price: parseFloat(book.price),
      quantity: book.quantity,
      summary: book.summary || ''
    });
  } catch (error) {
    console.error('Error retrieving book:', error);
    res.status(500).json({ message: 'Internal server error' });
  }
}

// Get Related Books endpoint with circuit breaker
app.get('/books/:isbn/related-books', async (req, res) => {
  try {
    const isbn = req.params.isbn;
    
    // Get circuit breaker state
    const cbState = await getCircuitBreakerState();
    const now = Date.now();
    
    // Check if circuit is open
    if (cbState.state === 'open') {
      const timeSinceOpened = now - cbState.openedAt;
      
      // If less than 60 seconds, immediately return 503
      if (timeSinceOpened < CIRCUIT_OPEN_DURATION_MS) {
        console.log('Circuit is open, returning 503 immediately');
        return res.status(503).json({ message: 'Service temporarily unavailable' });
      }
      
      // More than 60 seconds - try to call the service (half-open state)
      console.log('Circuit half-open, attempting to call recommendation service');
    }
    
    // Try to call the recommendation service
    try {
      const response = await axios.get(
        `${RECOMMENDATION_SERVICE_URL}/recommendations/${isbn}`,
        { timeout: TIMEOUT_MS }
      );
      
      // Success - close the circuit if it was open
      if (cbState.state === 'open') {
        console.log('Recommendation service responded, closing circuit');
        await setCircuitBreakerState('closed');
      }
      
      // Check if we got recommendations
      if (response.data && Array.isArray(response.data) && response.data.length > 0) {
        return res.status(200).json(response.data);
      } else {
        return res.status(204).send();
      }
      
    } catch (error) {
      // Timeout or error occurred
      if (error.code === 'ECONNABORTED' || error.code === 'ETIMEDOUT') {
        console.log('Recommendation service timed out, opening circuit');
        await setCircuitBreakerState('open', now);
        return res.status(504).json({ message: 'Gateway timeout' });
      }
      
      // If circuit was in half-open state and call failed, keep it open
      if (cbState.state === 'open') {
        console.log('Recommendation service failed in half-open state, keeping circuit open');
        await setCircuitBreakerState('open', now);
        return res.status(503).json({ message: 'Service temporarily unavailable' });
      }
      
      // First failure - open the circuit
      console.log('Recommendation service failed, opening circuit');
      await setCircuitBreakerState('open', now);
      return res.status(504).json({ message: 'Gateway timeout' });
    }
    
  } catch (error) {
    console.error('Error in related-books endpoint:', error);
    res.status(500).json({ message: 'Internal server error' });
  }
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`Book service listening on port ${PORT}`);
});
