# Roadmap: Image Steganography Tool

## The Goal
Build a tool that hides a secret, encrypted text message inside the pixels of a normal photograph, demonstrating "Security through Obscurity" combined with Cryptography.

## Phase 1: Understanding Images (Python)
**Step 1: Pixels and RGB**
*   **Concept:** Computers view images as a grid of pixels. Each pixel has three values: Red, Green, and Blue (0 to 255).
*   **Action:** Use Python's `Pillow` (PIL) library to open a sample image, pick a random coordinate, and print its RGB numbers.

## Phase 2: Data Manipulation
**Step 2: Binary Conversion**
*   **Concept:** To hide text in numbers, we must convert the text to binary (1s and 0s). 
*   **Action:** Write a Python function that takes a string like "Secret" and converts it into a continuous string of binary digits.

**Step 3: LSB (Least Significant Bit) Injection**
*   **Concept:** The number 255 in binary is `11111111`. If we change the last bit to a 0 (`11111110`), the value becomes 254. In color terms, human eyes cannot tell the difference between Red 255 and Red 254. 
*   **Action:** Write a script that takes the binary of your secret message, and replaces the very last bit of the RGB values in your image with your secret bits. Save the new "infected" image.

**Step 4: LSB Extraction**
*   **Action:** Write the reverse script. It opens the "infected" image, reads the last bit of every pixel, pieces them back together into binary, and translates it back into text!

## Phase 3: The Ultimate Security Combo
**Step 5: Encrypt BEFORE Hiding**
*   **Concept:** Steganography hides the *existence* of a message, but if someone knows it's there, they can extract it easily. We need to encrypt the message first.
*   **Action:** Combine this project with the AES Encryption logic from the Note-Taking app. First, encrypt the text with a password (AES). Then, hide the encrypted ciphertext into the image (LSB). 
*   **Outcome:** Even if a hacker extracts the hidden data from the image, they will just find encrypted gibberish without your password!

## Phase 4: The Mobile App (Flutter/Android)
**Step 6: Image Selection UI**
*   **Action:** Build a mobile app using the `image_picker` package to let the user select a photo from their gallery or take a new one with the camera.

**Step 7: The Hiding Interface**
*   **Action:** Add a text field to type the secret message and a "Hide & Save" button that processes the image and saves it back to the phone's gallery. Add an "Extract" button to read an image and pop up an alert box with the hidden text.

## 🌟 Bonus Feature Ideas
*   **Capacity Warning:** Images can only hold so much text based on their resolution. Add a calculator that tells the user "You can type up to 500 more characters" based on the image size they selected.
