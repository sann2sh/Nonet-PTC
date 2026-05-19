<?php
header("Content-Type: application/json");
header("Access-Control-Allow-Origin: *");

// DB CONFIG
require_once 'db_config.php';
$conn = get_db_connection();

$input = json_decode(file_get_contents("php://input"), true);
if (!isset($input['username'], $input['amount'])) {
    echo json_encode(["status" => "error", "message" => "Missing fields"]);
    exit;
}

$username = $conn->real_escape_string($input['username']);
$amount = floatval($input['amount']);

if ($amount <= 0) {
    echo json_encode(["status" => "error", "message" => "Invalid amount"]);
    exit;
}

// Check if user exists
$check_user = $conn->prepare("SELECT id FROM user_info WHERE username = ?");
$check_user->bind_param("s", $username);
$check_user->execute();
$check_user->store_result();

if ($check_user->num_rows === 0) {
    echo json_encode(["status" => "error", "message" => "User '$username' not found!"]);
    $check_user->close();
    exit;
}
$check_user->close();

$sql = "INSERT INTO orders (username, amount, status) VALUES ('$username', '$amount', 'pending')";

if ($conn->query($sql) === TRUE) {
    $order_id = $conn->insert_id;
    echo json_encode([
        "status" => "success",
        "order_id" => $order_id,
        "display_amount" => $amount,
        "username" => $username
    ]);
} else {
    echo json_encode(["status" => "error", "message" => "Error creating order: " . $conn->error]);
}

$conn->close();
?>
