<?php
require_once 'db_config.php';

function creditUser($conn, $username, $amount, $txn_remark = "Topup", $second_party = "System") {

    if ($amount <= 0) {
        return ["status" => "error", "msg" => "Invalid amount"];
    }

    // Generate TXN ID
    $timestamp = time();
    $txn_id = bin2hex(random_bytes(16));
    $remark = $txn_remark . " | TXN:" . $txn_id;

    // Start atomic transaction
    $conn->begin_transaction();

    try {
        // 1. Credit balance
        $stmt = $conn->prepare("UPDATE user_info SET balance = balance + ? WHERE username = ?");
        if (!$stmt) {
            throw new Exception("Prepare failed (credit): " . $conn->error);
        }

        $stmt->bind_param("ds", $amount, $username);
        if (!$stmt->execute()) {
            throw new Exception("Execute failed (credit): " . $stmt->error);
        }

        // Optional: check user exists
        if ($stmt->affected_rows === 0) {
            throw new Exception("User not found");
        }

        $stmt->close();

        // 2. Log transaction
        $stmt2 = $conn->prepare("
            INSERT INTO transactions 
            (username, type, amount, timestamp, qr_hash, payment_status, remarks, secondparty)
            VALUES (?, 'credit', ?, ?, 'topup', 'completed', ?, ?)
        ");

        if (!$stmt2) {
            throw new Exception("Prepare failed (txn log): " . $conn->error);
        }

        $stmt2->bind_param("sdiss", $username, $amount, $timestamp, $remark, $second_party);
        if (!$stmt2->execute()) {
            throw new Exception("Execute failed (txn log): " . $stmt2->error);
        }

        $stmt2->close();

        // 3. Commit
        $conn->commit();

        return [
            "status" => "success",
            "msg" => "Wallet credited successfully",
            "txn_id" => $txn_id
        ];

    } catch (Exception $e) {
        $conn->rollback();
        return [
            "status" => "error",
            "msg" => $e->getMessage()
        ];
    }
}
