const express = require('express');
const mysql = require('mysql2/promise');
const { Kafka } = require('kafkajs');
require('dotenv').config();

const app = express();
app.use(express.json());

// Database connection pool
const pool = mysql.createPool({
  host: process.env.DB_HOST,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME || 'customers_db',
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0
});

// Kafka configuration
const kafkaBrokers = (process.env.KAFKA_BROKERS || '98.88.99.206:9092,34.195.107.7:9092,54.221.160.63:9092').split(',');
const kafkaTopic = process.env.KAFKA_TOPIC || 'customer.evt';

const kafka = new Kafka({
  clientId: 'customer-service',
  brokers: kafkaBrokers,
  retry: {
    retries: 3,
    initialRetryTime: 100,
    maxRetryTime: 30000
  }
});

const producer = kafka.producer();
let producerConnected = false;

// Connect producer on startup
(async () => {
  try {
    await producer.connect();
    producerConnected = true;
    console.log('Kafka producer connected');
  } catch (error) {
    console.error('Failed to connect Kafka producer:', error);
  }
})();

// Send message to Kafka
async function sendCustomerRegisteredEvent(customer) {
  if (!producerConnected) {
    console.error('Kafka producer not connected, skipping event');
    return;
  }
  
  try {
    await producer.send({
      topic: kafkaTopic,
      messages: [
        {
          value: JSON.stringify(customer)
        }
      ]
    });
    console.log('Customer registered event sent to Kafka');
  } catch (error) {
    console.error('Error sending message to Kafka:', error);
  }
}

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

    // Send customer registered event to Kafka
    sendCustomerRegisteredEvent(customer).catch(err => {
      console.error('Failed to send Kafka event:', err);
    });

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
