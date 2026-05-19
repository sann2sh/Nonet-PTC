<?php
header('Content-Type: text/event-stream');
header('Cache-Control: no-cache');
header('Connection: keep-alive');

// DB CONFIG
require_once 'db_config.php';

$order_id = isset($_GET['order_id']) ? intval($_GET['order_id']) : 0;

if ($order_id == 0) {
    echo "data: " . json_encode(["status" => "error", "message" => "Invalid Order ID"]) . "\n\n";
    flush();
    exit;
}

// Set script timeout to unlimited to keep connection open
set_time_limit(0);

$conn = get_db_connection();

while (true) {
    // Check order status
    $sql = "SELECT status FROM orders WHERE id = $order_id";
    $result = $conn->query($sql);
    
    if ($result && $result->num_rows > 0) {
        $row = $result->fetch_assoc();
        $status = $row['status'];
        
        if ($status === 'success') {
            echo "data: " . json_encode(["status" => "success", "message" => "Payment Verified!"]) . "\n\n";
            ob_flush();
            flush();
            break; // Stop loop once success
        } elseif ($status === 'failed') {
            echo "data: " . json_encode(["status" => "failed", "message" => "Payment Failed"]) . "\n\n";
            ob_flush();
            flush();
            break;
        }
    }
    
    // Heartbeat to keep connection alive
    echo "event: ping\n";
    echo "data: {}\n\n";
    ob_flush();
    flush();

    // Reconnect DB if lost (optional usually for long scripts, but here loop is short interval)
    if (!$conn->ping()) {
        $conn->close();
        $conn = get_db_connection();
    }
    
    sleep(2); // Check every 2 seconds
}

$conn->close();
?>
