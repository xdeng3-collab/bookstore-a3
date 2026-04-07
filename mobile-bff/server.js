const express = require('express');
const axios = require('axios');
require('dotenv').config();

const app = express();
app.use(express.json());

const BACKEND_BASE_URL = process.env.URL_BASE_BACKEND_SERVICES || 'http://localhost:3000';
const JWT_SECRET = 'cmu.edu'; // For validation

// Decode JWT payload (Base64URL decode)
function decodeJWT(token) {
  try {
    const parts = token.split('.');
    if (parts.length !== 3) return null;
    
    const payload = parts[1];
    // Base64URL decode
    const base64 = payload.replace(/-/g, '+').replace(/_/g, '/');
    const jsonPayload = Buffer.from(base64, 'base64').toString('utf8');
    return JSON.parse(jsonPayload);
  } catch (error) {
    return null;
  }
}

// Validate JWT token
function validateJWT(req, res, next) {
  const authHeader = req.headers.authorization;
  
  if (!authHeader) {
    return res.status(401).json({ message: 'Authorization header missing' });
  }

  const parts = authHeader.split(' ');
  if (parts.length !== 2 || parts[0] !== 'Bearer') {
    return res.status(401).json({ message: 'Invalid authorization header format' });
  }

  const token = parts[1];
  const payload = decodeJWT(token);

  if (!payload) {
    return res.status(401).json({ message: 'Invalid token' });
  }

  // Validate claims
  const validUsers = ['starlord', 'gamora', 'drax', 'rocket', 'groot'];
  
  if (!payload.sub || !validUsers.includes(payload.sub)) {
    return res.status(401).json({ message: 'Invalid subject claim' });
  }

  if (!payload.exp || payload.exp * 1000 < Date.now()) {
    return res.status(401).json({ message: 'Token expired' });
  }

  if (!payload.iss || payload.iss !== 'cmu.edu') {
    return res.status(401).json({ message: 'Invalid issuer claim' });
  }

  req.user = payload;
  next();
}

// Status endpoint
app.get('/status', (req, res) => {
  res.set('Content-Type', 'text/plain');
  res.status(200).send('OK');
});

// Book endpoints - proxy to book service with mobile transformations
app.post('/books', validateJWT, async (req, res) => {
  try {
    const response = await axios.post(`${BACKEND_BASE_URL}/books`, req.body, {
      headers: { 'Content-Type': 'application/json' },
      validateStatus: () => true
    });
    
    if (response.headers.location) {
      res.set('Location', response.headers.location);
    }
    
    res.status(response.status).json(response.data);
  } catch (error) {
    console.error('Error proxying to book service:', error.message);
    res.status(500).json({ message: 'Internal server error' });
  }
});

app.put('/books/:isbn', validateJWT, async (req, res) => {
  try {
    const response = await axios.put(`${BACKEND_BASE_URL}/books/${req.params.isbn}`, req.body, {
      headers: { 'Content-Type': 'application/json' },
      validateStatus: () => true
    });
    
    res.status(response.status).json(response.data);
  } catch (error) {
    console.error('Error proxying to book service:', error.message);
    res.status(500).json({ message: 'Internal server error' });
  }
});

app.get('/books/isbn/:isbn', validateJWT, async (req, res) => {
  try {
    const response = await axios.get(`${BACKEND_BASE_URL}/books/isbn/${req.params.isbn}`, {
      validateStatus: () => true
    });
    
    if (response.status === 200 && response.data) {
      // Transform genre for mobile: replace "non-fiction" with 3
      const data = response.data;
      if (data.genre === 'non-fiction') {
        data.genre = 3;
      }
      res.status(response.status).json(data);
    } else {
      res.status(response.status).json(response.data);
    }
  } catch (error) {
    console.error('Error proxying to book service:', error.message);
    res.status(500).json({ message: 'Internal server error' });
  }
});

app.get('/books/:isbn', validateJWT, async (req, res) => {
  try {
    const response = await axios.get(`${BACKEND_BASE_URL}/books/${req.params.isbn}`, {
      validateStatus: () => true
    });
    
    if (response.status === 200 && response.data) {
      // Transform genre for mobile: replace "non-fiction" with 3
      const data = response.data;
      if (data.genre === 'non-fiction') {
        data.genre = 3;
      }
      res.status(response.status).json(data);
    } else {
      res.status(response.status).json(response.data);
    }
  } catch (error) {
    console.error('Error proxying to book service:', error.message);
    res.status(500).json({ message: 'Internal server error' });
  }
});

app.get('/books/:isbn/related-books', validateJWT, async (req, res) => {
  try {
    const response = await axios.get(`${BACKEND_BASE_URL}/books/${req.params.isbn}/related-books`, {
      validateStatus: () => true
    });
    
    if (response.status === 204) {
      return res.status(204).send();
    }
    
    res.status(response.status).json(response.data);
  } catch (error) {
    console.error('Error proxying to book service:', error.message);
    res.status(500).json({ message: 'Internal server error' });
  }
});

// Customer endpoints - proxy to customer service with mobile transformations
app.post('/customers', validateJWT, async (req, res) => {
  try {
    const response = await axios.post(`${BACKEND_BASE_URL}/customers`, req.body, {
      headers: { 'Content-Type': 'application/json' },
      validateStatus: () => true
    });
    
    if (response.headers.location) {
      res.set('Location', response.headers.location);
    }
    
    res.status(response.status).json(response.data);
  } catch (error) {
    console.error('Error proxying to customer service:', error.message);
    res.status(500).json({ message: 'Internal server error' });
  }
});

app.get('/customers/:id', validateJWT, async (req, res) => {
  try {
    const response = await axios.get(`${BACKEND_BASE_URL}/customers/${req.params.id}`, {
      validateStatus: () => true
    });
    
    if (response.status === 200 && response.data) {
      // Remove address fields for mobile
      const data = response.data;
      const { address, address2, city, state, zipcode, ...mobileData } = data;
      res.status(response.status).json(mobileData);
    } else {
      res.status(response.status).json(response.data);
    }
  } catch (error) {
    console.error('Error proxying to customer service:', error.message);
    res.status(500).json({ message: 'Internal server error' });
  }
});

app.get('/customers', validateJWT, async (req, res) => {
  try {
    const userId = req.query.userId;
    const url = userId 
      ? `${BACKEND_BASE_URL}/customers?userId=${encodeURIComponent(userId)}`
      : `${BACKEND_BASE_URL}/customers`;
    
    const response = await axios.get(url, {
      validateStatus: () => true
    });
    
    if (response.status === 200 && response.data) {
      // Remove address fields for mobile
      const data = response.data;
      const { address, address2, city, state, zipcode, ...mobileData } = data;
      res.status(response.status).json(mobileData);
    } else {
      res.status(response.status).json(response.data);
    }
  } catch (error) {
    console.error('Error proxying to customer service:', error.message);
    res.status(500).json({ message: 'Internal server error' });
  }
});

const PORT = process.env.PORT || 80;
app.listen(PORT, () => {
  console.log(`Mobile BFF listening on port ${PORT}`);
});
