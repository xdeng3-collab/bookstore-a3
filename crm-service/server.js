const { Kafka } = require('kafkajs');
const nodemailer = require('nodemailer');
require('dotenv').config();

// Kafka configuration
const kafkaBrokers = (process.env.KAFKA_BROKERS || '98.88.99.206:9092,34.195.107.7:9092,54.221.160.63:9092').split(',');
const kafkaTopic = process.env.KAFKA_TOPIC || 'customer.evt';
const kafkaGroupId = process.env.KAFKA_GROUP_ID || 'crm-service-group';

const kafka = new Kafka({
  clientId: 'crm-service',
  brokers: kafkaBrokers,
  retry: {
    retries: 5,
    initialRetryTime: 300,
    maxRetryTime: 30000
  }
});

const consumer = kafka.consumer({ groupId: kafkaGroupId });

// Email configuration
const transporter = nodemailer.createTransport({
  host: process.env.SMTP_HOST || 'smtp.gmail.com',
  port: parseInt(process.env.SMTP_PORT || '587'),
  secure: false,
  auth: {
    user: process.env.SMTP_USER,
    pass: process.env.SMTP_PASSWORD
  }
});

const fromEmail = process.env.FROM_EMAIL || process.env.SMTP_USER;
const andrewId = process.env.ANDREW_ID || 'student';

// Send welcome email
async function sendWelcomeEmail(customer) {
  try {
    const mailOptions = {
      from: fromEmail,
      to: customer.userId,
      subject: 'Activate your book store account',
      text: `Dear ${customer.name},

Welcome to the Book store created by ${andrewId}.

Exceptionally this time we won't ask you to click a link to activate your account.

Best regards,
The Bookstore Team`
    };

    const info = await transporter.sendMail(mailOptions);
    console.log('Email sent successfully:', info.messageId);
    console.log('Email sent to:', customer.userId);
  } catch (error) {
    console.error('Error sending email:', error);
  }
}

// Start the consumer
async function run() {
  try {
    // Connect to Kafka
    await consumer.connect();
    console.log('CRM service connected to Kafka');

    // Subscribe to the topic
    await consumer.subscribe({ topic: kafkaTopic, fromBeginning: false });
    console.log(`Subscribed to topic: ${kafkaTopic}`);

    // Process messages
    await consumer.run({
      eachMessage: async ({ topic, partition, message }) => {
        try {
          const customerData = JSON.parse(message.value.toString());
          console.log('Received customer registered event:', customerData);

          // Send welcome email
          await sendWelcomeEmail(customerData);
        } catch (error) {
          console.error('Error processing message:', error);
        }
      }
    });

    console.log('CRM service is running and listening for customer events...');
  } catch (error) {
    console.error('Error in CRM service:', error);
    process.exit(1);
  }
}

// Handle shutdown gracefully
process.on('SIGTERM', async () => {
  console.log('SIGTERM received, shutting down gracefully...');
  await consumer.disconnect();
  process.exit(0);
});

process.on('SIGINT', async () => {
  console.log('SIGINT received, shutting down gracefully...');
  await consumer.disconnect();
  process.exit(0);
});

// Start the service
run().catch(error => {
  console.error('Fatal error:', error);
  process.exit(1);
});
