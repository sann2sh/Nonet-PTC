<?php
ini_set('display_errors', 1);
ini_set('display_startup_errors', 1);
error_reporting(E_ALL);

header('Content-Type: text/plain');

// --- 1. DB connection ---
require_once 'db_config.php';
$conn = getDBConnection();

$conn->set_charset('utf8mb4');

// --- 2. Get email and new password from POST ---
$email = isset($_POST['email']) ? trim($_POST['email']) : '';
$newPassword = isset($_POST['new_password']) ? trim($_POST['new_password']) : '';

if ($email === '' || $newPassword === '') {
    echo 'Email and new password are required';
    exit();
}

// --- 3. Check if user has verified OTP (has a used OTP within last 10 minutes) ---
$check_stmt = $conn->prepare("SELECT id FROM password_reset_otps WHERE email = ? AND used = 1 AND expires_at > DATE_SUB(NOW(), INTERVAL 10 MINUTE) ORDER BY expires_at DESC LIMIT 1");
$check_stmt->bind_param("s", $email);
$check_stmt->execute();
$check_stmt->store_result();

if ($check_stmt->num_rows === 0) {
    echo 'OTP verification required. Please verify OTP first.';
    $check_stmt->close();
    $conn->close();
    exit();
}
$check_stmt->close();

// --- 4. Get username from email ---
$user_stmt = $conn->prepare("SELECT username FROM users WHERE email = ?");
$user_stmt->bind_param("s", $email);
$user_stmt->execute();
$user_stmt->bind_result($username);
$user_stmt->fetch();
$user_stmt->close();

if (!$username) {
    echo 'User not found';
    $conn->close();
    exit();
}

// --- 5. Update password ---
$update_stmt = $conn->prepare("UPDATE users SET password_hash = ? WHERE email = ?");
$update_stmt->bind_param("ss", $newPassword, $email);

if ($update_stmt->execute()) {
    // Delete all OTPs for this email after successful reset
    $delete_stmt = $conn->prepare("DELETE FROM password_reset_otps WHERE email = ?");
    $delete_stmt->bind_param("s", $email);
    $delete_stmt->execute();
    $delete_stmt->close();
    
    echo 'password_reset';
} else {
    echo 'Failed to reset password';
}

$update_stmt->close();
$conn->close();
?>

