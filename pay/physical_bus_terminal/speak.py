import subprocess

def speak_payment(amount=0, name=""):
    if name:
        text = f"Payment received {amount} from {name}"
    else:
        text = f"Payment received {amount}"

    subprocess.run(["espeak-ng", text])

if __name__ == "__main__":
    speak_payment("1", "San")

