<?php
ini_set('display_errors', 1);
ini_set('display_startup_errors', 1);
error_reporting(E_ALL);

header('Content-Type: text/plain');

require_once 'db_config.php';
$conn = getDBConnection();

$conn->set_charset('utf8mb4');

// --- 2. Get email from POST ---
$email = isset($_POST['email']) ? trim($_POST['email']) : '';
if ($email === '') {
    echo 'No email provided';
    exit();
}

// --- 3. Check if email exists and get username ---
$stmt = $conn->prepare("SELECT username FROM users WHERE email = ?");
$stmt->bind_param("s", $email);
$stmt->execute();
$stmt->store_result();

if ($stmt->num_rows === 0) {
    echo 'Email not found';
    $stmt->close();
    $conn->close();
    exit();
}

$stmt->bind_result($username);
$stmt->fetch();
$stmt->close();

// --- 4. Delete any existing OTP for this email ---
$delete_stmt = $conn->prepare("DELETE FROM password_reset_otps WHERE email = ?");
$delete_stmt->bind_param("s", $email);
$delete_stmt->execute();
$delete_stmt->close();

// --- 5. Generate 6-digit OTP ---
$otp = rand(100000, 999999);

// --- 6. Store OTP in database (expires in 10 minutes) ---
$insert_stmt = $conn->prepare("INSERT INTO password_reset_otps (email, otp, expires_at) VALUES (?, ?, DATE_ADD(NOW(), INTERVAL 10 MINUTE))");
$insert_stmt->bind_param("si", $email, $otp);
if (!$insert_stmt->execute()) {
    echo 'Failed to generate OTP';
    $insert_stmt->close();
    $conn->close();
    exit();
}
$insert_stmt->close();

// --- 7. Send email with OTP ---
$subject = "Password Reset OTP - Nonet";
$message = "Hello $username,\n\nYour password reset OTP is: $otp\n\nUsername: $username\n\nThis OTP will expire in 10 minutes.\n\nIf you did not request this, please ignore this email.";
$headers = "From: noreply@api.nonetpay.example.com\r\n";
$headers .= "Reply-To: noreply@api.nonetpay.example.com\r\n";
$headers .= "Content-Type: text/plain; charset=UTF-8\r\n";

if (mail($email, $subject, $message, $headers)) {
    echo 'otp_sent';
} else {
    echo 'Failed to send email';
}

$conn->close();
?>

