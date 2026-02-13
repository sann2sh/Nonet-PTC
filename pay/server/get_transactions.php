<?php
header('Content-Type: application/json');

// Database config
include 'db_config.php';



if ($conn->connect_error) {
    http_response_code(500);
    echo json_encode(['status' => 'error', 'error' => 'Database connection failed']);
    exit;
}
$conn->set_charset('utf8mb4');

// Get POST data
$username = isset($_POST['username']) ? trim($_POST['username']) : 
            (isset($_GET['username']) ? trim($_GET['username']) : '');

if (empty($username)) {
    http_response_code(400);
    echo json_encode(['status' => 'error', 'error' => 'Missing username']);
    exit;
}

// Optional: Get limit parameter (default to 30 most recent transactions)
$limit = isset($_POST['limit']) ? intval($_POST['limit']) : 
         (isset($_GET['limit']) ? intval($_GET['limit']) : 30);
$limit = max(1, min(100, $limit)); // Clamp between 1 and 100

// Prepare and execute query to get transactions for the user
// ONLY show transactions where username field matches the current user
// IMPORTANT: This excludes transactions where user is in secondparty field
// Using case-insensitive comparison with LOWER()
$stmt = $conn->prepare("
    SELECT id, username, type, amount, timestamp, qr_hash, payment_status, remarks, secondparty 
    FROM transactions 
    WHERE LOWER(TRIM(username)) = LOWER(TRIM(?))
    ORDER BY timestamp DESC 
    LIMIT ?
");
$stmt->bind_param('si', $username, $limit);
$stmt->execute();
$result = $stmt->get_result();

$transactions = [];
while ($row = $result->fetch_assoc()) {
    // Convert timestamp to ISO format for easier parsing in Flutter
    $row['date'] = date('Y-m-d H:i:s', $row['timestamp']);
    $transactions[] = $row;
}

if (count($transactions) > 0) {
    echo json_encode([
        'status' => 'success',
        'transactions' => $transactions
    ]);
} else {
    // Return success with empty array if no transactions found
    echo json_encode([
        'status' => 'success',
        'transactions' => []
    ]);
}

$stmt->close();
$conn->close();
?>


