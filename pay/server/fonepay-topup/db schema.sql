-- Add orders table to track topup requests
USE nonet;



CREATE TABLE IF NOT EXISTS payment_logs (
    id INT AUTO_INCREMENT PRIMARY KEY,
    rrn VARCHAR(50) NOT NULL UNIQUE,
    sender VARCHAR(100),
    amount DECIMAL(10, 2),
    remarks TEXT,
    raw_body TEXT,
    received_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);


CREATE TABLE IF NOT EXISTS orders (
    id INT AUTO_INCREMENT PRIMARY KEY,
    username VARCHAR(100) NOT NULL,
    amount DECIMAL(10, 2) NOT NULL,
    status ENUM('pending', 'success', 'failed') DEFAULT 'pending',
    payment_log_id INT DEFAULT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FULLTEXT(username)
);

-- Reset Auto Increment to start from 70000 for easier remarks parsing
ALTER TABLE orders AUTO_INCREMENT = 10;
