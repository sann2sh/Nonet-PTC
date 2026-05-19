<?php
header("Content-Type: application/json");
header("Access-Control-Allow-Origin: *");

require_once 'db_config.php';
$conn = get_db_connection();

$order_id = isset($_GET['order_id']) ? intval($_GET['order_id']) : 0;

if ($order_id == 0) {
    echo json_encode(["status" => "error", "message" => "Invalid Order ID"]);
    exit;
}

$sql = "SELECT status FROM orders WHERE id = $order_id";
$result = $conn->query($sql);

if ($result && $result->num_rows > 0) {
    $row = $result->fetch_assoc();
    $status = $row['status'];
    echo json_encode(["status" => "success", "order_status" => $status]);
} else {
    echo json_encode(["status" => "error", "message" => "Order not found"]);
}

$conn->close();
?>
