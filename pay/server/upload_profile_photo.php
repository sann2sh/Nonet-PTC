<?php
ini_set('display_errors', 1);
ini_set('display_startup_errors', 1);
error_reporting(E_ALL);

header('Content-Type: application/json');
require_once 'db_config.php';
$conn = getDBConnection();


if ($conn->connect_error) {
    echo json_encode(['status' => 'error', 'error' => 'DB connection failed']);
    exit();
}
$conn->set_charset('utf8mb4');

$username = isset($_POST['username']) ? trim($_POST['username']) : '';
$imageBase64 = isset($_POST['image_base64']) ? trim($_POST['image_base64']) : '';

if ($username === '' || $imageBase64 === '') {
    echo json_encode(['status' => 'error', 'error' => 'Missing username or image data']);
    exit();
}

// Remove potential data URI prefix
if (strpos($imageBase64, 'base64,') !== false) {
    $parts = explode('base64,', $imageBase64);
    $imageBase64 = end($parts);
}

$imageData = base64_decode($imageBase64);
if ($imageData === false) {
    echo json_encode(['status' => 'error', 'error' => 'Invalid image data']);
    exit();
}

$uploadDir = realpath(__DIR__ . '/..');
if ($uploadDir === false) {
    echo json_encode(['status' => 'error', 'error' => 'Unable to resolve upload directory']);
    exit();
}
$uploadDir .= '/uploads/profile_photos/';

if (!is_dir($uploadDir) && !mkdir($uploadDir, 0755, true)) {
    echo json_encode(['status' => 'error', 'error' => 'Unable to create upload directory']);
    exit();
}

if (!is_writable($uploadDir)) {
    echo json_encode(['status' => 'error', 'error' => 'Upload directory is not writable']);
    exit();
}

$fileName = $username . '_' . time() . '.jpg';
$filePath = $uploadDir . $fileName;

if (file_put_contents($filePath, $imageData, LOCK_EX) === false) {
    echo json_encode(['status' => 'error', 'error' => 'Unable to save image']);
    exit();
}

$relativePath = $fileName;

$stmt = $conn->prepare("INSERT INTO user_profile_photos (username, file_path)
VALUES (?, ?)
ON DUPLICATE KEY UPDATE file_path = VALUES(file_path), updated_at = NOW()");
$stmt->bind_param("ss", $username, $relativePath);

if ($stmt->execute()) {
    $basePhotoUrl = 'https://api.nonetpay.example.com/uploads/profile_photos/';
    echo json_encode([
        'status' => 'success',
        'profile_image_url' => $basePhotoUrl . $relativePath
    ]);
} else {
    echo json_encode(['status' => 'error', 'error' => 'Failed to update database']);
}

$stmt->close();
$conn->close();
?>

