import subprocess

def speak_amount(amount = 100):
    text = f"Payment received {amount}"
    subprocess.run(["espeak-ng", text])

if __name__ == "__main__":
    speak_amount(100)
