<?php
ini_set('display_errors', 1);
ini_set('display_startup_errors', 1);
error_reporting(E_ALL);

header('Content-Type: text/plain');

require_once 'db_config.php';
$conn = getDBConnection();

$conn->set_charset('utf8mb4');

// --- 2. Get email and OTP from POST ---
$email = isset($_POST['email']) ? trim($_POST['email']) : '';
$otp = isset($_POST['otp']) ? trim($_POST['otp']) : '';

if ($email === '' || $otp === '') {
    echo 'Email and OTP are required';
    exit();
}

// --- 3. Verify OTP ---
$stmt = $conn->prepare("SELECT id FROM password_reset_otps WHERE email = ? AND otp = ? AND expires_at > NOW() AND used = 0");
$stmt->bind_param("si", $email, $otp);
$stmt->execute();
$stmt->store_result();

if ($stmt->num_rows > 0) {
    // Mark OTP as used
    $update_stmt = $conn->prepare("UPDATE password_reset_otps SET used = 1 WHERE email = ? AND otp = ?");
    $update_stmt->bind_param("si", $email, $otp);
    $update_stmt->execute();
    $update_stmt->close();
    
    echo 'otp_verified';
} else {
    echo 'Invalid or expired OTP';
}

$stmt->close();
$conn->close();
?>

