<?php
header('Content-Type: application/json');

$response = [
    'status' => 'success',
    'latest_version' => '1.0.0',
    'build_number' => 1,
    'update_url' => 'https://santoshray.com.np/nonet/update/',
    'force_update' => true,
    'message' => 'A new version is available. Please update to continue using the app.'
];

echo json_encode($response);
exit;
?>
