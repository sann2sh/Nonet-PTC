<?php
header("Content-Type: application/json");

// Database credentials
require_once 'db_config.php';
$conn = get_db_connection();

// Get JSON Input
$data = json_decode(file_get_contents("php://input"), true);

if (!isset($data['rrn']) || !isset($data['amount'])) {
    echo json_encode(["status" => "error", "message" => "Missing required fields"]);
    exit();
}

$rrn = $conn->real_escape_string($data['rrn']);
$sender = $conn->real_escape_string($data['sender'] ?? '');
$amount = $conn->real_escape_string($data['amount']);
$remarks = $conn->real_escape_string($data['remarks'] ?? '');
$raw_body = $conn->real_escape_string($data['raw_body'] ?? '');

// 1. DUPLICATE CHECK
$check_stmt = $conn->prepare("SELECT id FROM payment_logs WHERE rrn = ?");
$check_stmt->bind_param("s", $rrn);
$check_stmt->execute();
$check_stmt->store_result();

if ($check_stmt->num_rows > 0) {
    // RRN already exists - REJECT
    $check_stmt->close();
    echo json_encode(["status" => "error", "message" => "Duplicate RRN. Payment already logged."]);
    exit;
}
$check_stmt->close();

// 2. LOG PAYMENT (New Record)
$log_stmt = $conn->prepare("INSERT INTO payment_logs (rrn, sender, amount, remarks, raw_body) VALUES (?, ?, ?, ?, ?)");
$log_stmt->bind_param("ssdss", $rrn, $sender, $amount, $remarks, $raw_body);

$log_id = 0;
if ($log_stmt->execute()) {
    $log_id = $log_stmt->insert_id;
} else {
    echo json_encode(["status" => "error", "message" => "Log Error: " . $log_stmt->error]);
    exit;
}
$log_stmt->close();

// ---------------- BUSINESS LOGIC: MATCH ORDER ----------------
require_once 'topup_credit.php';

$matched = false;
$msg = "Logged";

if (is_numeric($remarks)) {
    $order_id = intval($remarks);
    
    // Check pending order
    $stmt = $conn->prepare("SELECT id, username, amount FROM orders WHERE id = ? AND status = 'pending'");
    $stmt->bind_param("i", $order_id);
    $stmt->execute();
    $res = $stmt->get_result();

    if ($res && $row = $res->fetch_assoc()) {
        $db_amount = floatval($row['amount']);
        $pay_amount = floatval($amount);
        $username = $row['username'];
        
        // Exact match logic
        if (abs($db_amount - $pay_amount) == 0.00) {
            
            // 1. Credit User using Shared Function
            $txn_remark = "Topup (Auto) | RRN:$rrn"; 
            $credit_res = creditUser($conn, $username, $pay_amount, $txn_remark, 'Topup');

            if ($credit_res['status'] === 'success') {
                // 2. Update Order Status
                $conn->query("UPDATE orders SET status = 'success', payment_log_id = $log_id WHERE id = $order_id");
                
                $matched = true;
                $msg = "Logged & Order #$order_id Completed";
            } else {
                $msg = "Logged but Credit Failed: " . $credit_res['message'];
            }
        }
    }
    $stmt->close();
}




$conn->commit();
$conn->close();

echo json_encode(["status" => "success", "message" => $msg]);
?>
