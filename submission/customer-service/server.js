const express = require('express');
const mysql = require('mysql2/promise');
require('dotenv').config();

const app = express();
app.use(express.json());

// Database connection pool
const pool = mysql.createPool({
  host: process.env.DB_HOST,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME,
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0
});

// Validate email
function isValidEmail(email) {
  const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
  return emailRegex.test(email);
}

// Validate US state
function isValidState(state) {
  const states = [
    'AL', 'AK', 'AZ', 'AR', 'CA', 'CO', 'CT', 'DE', 'FL', 'GA',
    'HI', 'ID', 'IL', 'IN', 'IA', 'KS', 'KY', 'LA', 'ME', 'MD',
    'MA', 'MI', 'MN', 'MS', 'MO', 'MT', 'NE', 'NV', 'NH', 'NJ',
    'NM', 'NY', 'NC', 'ND', 'OH', 'OK', 'OR', 'PA', 'RI', 'SC',
    'SD', 'TN', 'TX', 'UT', 'VT', 'VA', 'WA', 'WV', 'WI', 'WY'
  ];
  return states.includes(state);
}

// Status endpoint
app.get('/status', (req, res) => {
  res.set('Content-Type', 'text/plain');
  res.status(200).send('OK');
});

// Add Customer endpoint
app.post('/customers', async (req, res) => {
  try {
    const { userId, name, phone, address, address2, city, state, zipcode } = req.body;

    // Validate required fields (address2 is optional)
    if (!userId || !name || !phone || !address || !city || !state || !zipcode) {
      return res.status(400).json({ message: 'Missing required fields' });
    }

    // Validate email
    if (!isValidEmail(userId)) {
      return res.status(400).json({ message: 'Invalid email address' });
    }

    // Validate state
    if (!isValidState(state)) {
      return res.status(400).json({ message: 'Invalid state abbreviation' });
    }

    // Check if userId already exists
    const [existing] = await pool.query(
      'SELECT id FROM customers WHERE userId = ?',
      [userId]
    );

    if (existing.length > 0) {
      return res.status(422).json({ message: 'This user ID already exists in the system.' });
    }

    // Insert customer
    const [result] = await pool.query(
      'INSERT INTO customers (userId, name, phone, address, address2, city, state, zipcode) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [userId, name, phone, address, address2 || '', city, state, zipcode]
    );

    const customerId = result.insertId;

    const customer = {
      id: customerId,
      userId,
      name,
      phone,
      address,
      address2: address2 || '',
      city,
      state,
      zipcode
    };

    res.set('Location', `/customers/${customerId}`);
    res.status(201).json(customer);
  } catch (error) {
    console.error('Error adding customer:', error);
    res.status(500).json({ message: 'Internal server error' });
  }
});

// Retrieve Customer by ID endpoint
app.get('/customers/:id', async (req, res) => {
  try {
    const customerId = parseInt(req.params.id);

    if (isNaN(customerId)) {
      return res.status(400).json({ message: 'Invalid customer ID' });
    }

    const [rows] = await pool.query(
      'SELECT * FROM customers WHERE id = ?',
      [customerId]
    );

    if (rows.length === 0) {
      return res.status(404).json({ message: 'Customer not found' });
    }

    const customer = rows[0];
    res.status(200).json({
      id: customer.id,
      userId: customer.userId,
      name: customer.name,
      phone: customer.phone,
      address: customer.address,
      address2: customer.address2,
      city: customer.city,
      state: customer.state,
      zipcode: customer.zipcode
    });
  } catch (error) {
    console.error('Error retrieving customer:', error);
    res.status(500).json({ message: 'Internal server error' });
  }
});

// Retrieve Customer by user ID endpoint
app.get('/customers', async (req, res) => {
  try {
    const { userId } = req.query;

    if (!userId) {
      return res.status(400).json({ message: 'Missing userId parameter' });
    }

    // Validate email format BEFORE querying database
    if (!isValidEmail(userId)) {
      return res.status(400).json({ message: 'Invalid email format' });
    }

    const [rows] = await pool.query(
      'SELECT * FROM customers WHERE userId = ?',
      [userId]
    );

    if (rows.length === 0) {
      return res.status(404).json({ message: 'Customer not found' });
    }

    const customer = rows[0];
    res.status(200).json({
      id: customer.id,
      userId: customer.userId,
      name: customer.name,
      phone: customer.phone,
      address: customer.address,
      address2: customer.address2,
      city: customer.city,
      state: customer.state,
      zipcode: customer.zipcode
    });
  } catch (error) {
    console.error('Error retrieving customer:', error);
    res.status(500).json({ message: 'Internal server error' });
  }
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`Customer service listening on port ${PORT}`);
});
