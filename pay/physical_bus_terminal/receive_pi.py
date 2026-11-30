import cv2
import requests
import json
import time
import os  # <--- Added to run mpg123
from pyzbar.pyzbar import decode
from speak import speak_payment

# --- Configuration ---
API_URL = os.environ.get(
    "NONET_API_URL",
    "https://api.nonetpay.example.com/api/v1/payments/verify-qr",
)
OPERATOR_TOKEN = os.environ.get("NONET_OPERATOR_TOKEN", "")
COOLDOWN_SECONDS = 5.0

def validate_qr_content(data):
    try:
        payload = json.loads(data)
        required_fields = ["username", "amount", "timestamp", "signature"]
        for field in required_fields:
            if field not in payload:
                print(f"[!] Invalid QR: Missing field '{field}'")
                return None
        return payload
    except json.JSONDecodeError:
        print("[!] Invalid QR: Not a JSON format")
        return None

def main():
    cap = cv2.VideoCapture(0)
    cap.set(3, 640)
    cap.set(4, 480)

    print(f"System Ready. Scanning for QR codes...")

    last_scan_time = 0
    last_qr_data = ""

    while True:
        success, frame = cap.read()
        if not success:
            print("Camera error. Retrying...")
            time.sleep(1)
            continue

        decoded_objs = decode(frame)

        for obj in decoded_objs:
            qr_data_str = obj.data.decode('utf-8')
            current_time = time.time()

            if qr_data_str != last_qr_data or (current_time - last_scan_time > COOLDOWN_SECONDS):
                
                print(f"\n--- New QR Detected ---")
                
                payload = validate_qr_content(qr_data_str)
                
                if payload:
                    try:
                        print("[>>] Sending signed QR payload for settlement...")
                        headers = {"Authorization": f"Bearer {OPERATOR_TOKEN}"} if OPERATOR_TOKEN else {}
                        response = requests.post(API_URL, json=payload, headers=headers, timeout=5)
                        
                        try:
                            server_data = response.json()
                            status = server_data.get("status")
                            msg = server_data.get("msg")

                            # --- NEW LOGIC START ---
                            
                            if status == "success":
                                print(payload)
                                print(f"[*] Success! Amount: {payload['amount']}")
                                speak_payment(payload['amount'], payload["username"])

                            elif status == "error" and msg == "Qr already used":
                                print("[!] QR Already Used")
                                os.system("mpg123 error.mp3")

                            else:
                                print(f"[?] Unknown Response: {server_data}")
                                os.system("mpg123 error.mp3") # Fallback audio

                            # --- NEW LOGIC END ---

                        except json.JSONDecodeError:
                            print("[!] Error: Server response not JSON")
                            os.system("mpg123 error.mp3")
                            
                    except requests.exceptions.RequestException as e:
                        print(f"[X] Network Error: {e}")
                        os.system("mpg123 error.mp3")
                
                last_qr_data = qr_data_str
                last_scan_time = current_time

        # Comment out the next 2 lines if you don't have a monitor connected
        cv2.imshow('Scanner Feed', frame)
        if cv2.waitKey(1) & 0xFF == ord('q'):
            break

    cap.release()
    cv2.destroyAllWindows()

if __name__ == "__main__":
    main()
