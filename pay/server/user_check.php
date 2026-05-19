<?php
ini_set('display_errors', 1);
ini_set('display_startup_errors', 1);
error_reporting(E_ALL);

header('Content-Type: application/json');

// --- 1. DB connection ---
require_once 'db_config.php';
$conn = getDBConnection();


if ($conn->connect_error) {
    echo json_encode(['status' => 'error', 'error' => 'DB connection failed']);
    exit();
}
$conn->set_charset('utf8mb4');

// --- 2. Get username from POST ---
$username = isset($_POST['username']) ? trim($_POST['username']) : '';
if ($username === '') {
    echo json_encode(['status' => 'error', 'error' => 'No username provided']);
    exit();
}

// --- 3. Prepare and execute query ---
$stmt = $conn->prepare("SELECT ui.id, ui.username, ui.device_id, ui.name, ui.public_key, ui.public_key_created_at, ui.balance, upp.file_path
FROM user_info ui
LEFT JOIN user_profile_photos upp ON ui.username = upp.username
WHERE ui.username = ?");
$stmt->bind_param("s", $username);
$stmt->execute();
$stmt->store_result();

// --- 4. Bind results and fetch ---
if ($stmt->num_rows > 0) {
    $stmt->bind_result($id, $username, $device_id, $name, $public_key, $created_at, $balance, $file_path);
    $stmt->fetch();

    $basePhotoUrl = 'https://api.nonetpay.example.com/uploads/profile_photos/';
    $profileImageUrl = $file_path ? $basePhotoUrl . $file_path : null;

    $response = [
        'status' => 'success',
        'id' => $id,
        'username' => $username,
        'device_id' => $device_id,
        'name' => $name,
        'public_key' => $public_key,
        'public_key_created_at' => $created_at,
        'balance' => $balance,
        'profile_image_url' => $profileImageUrl
    ];
    echo json_encode($response);
} else {
    echo json_encode(['status' => 'no user']);
}

$stmt->close();
$conn->close();
?>
