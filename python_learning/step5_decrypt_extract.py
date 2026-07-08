# ==============================================================================
# Step 5: Hardened Encryption & Seeded Pixel Scattering (Decryption Script)
# ==============================================================================
# This script is the reverse of step5_encrypt_hide.py:
# 1. Open the secure stego-image (PNG).
# 2. Derive pixel scattering coordinates using the password key seed.
# 3. Extract the length header and payload bytes from the scattered LSBs.
# 4. Extract headers: [16 bytes Salt] + [16 bytes IV] + [32 bytes HMAC] + [Ciphertext].
# 5. Derive key material using PBKDF2-HMAC-SHA256.
# 6. Verify HMAC-SHA256 signature (Encrypt-then-Mac check).
# 7. Decrypt ciphertext using AES-256-CBC and unpackage typemarkered payload.
# ==============================================================================

import os
import hashlib
import hmac
from PIL import Image

# Import cryptography modules
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
from cryptography.hazmat.primitives import padding
from cryptography.hazmat.backends import default_backend

class SeededRandom:
    def __init__(self, seed: int):
        self._state = seed & 0xFFFFFFFF

    def next_int(self) -> int:
        self._state = (1664525 * self._state + 1013904223) & 0xFFFFFFFF
        return self._state

    def next_range(self, max_val: int) -> int:
        if max_val <= 0:
            return 0
        return self.next_int() % max_val

def decrypt_hardened(encrypted_payload: bytes, password: str) -> bytes:
    """Decrypts and verifies the integrity of the payload."""
    if len(encrypted_payload) < 64:
        raise ValueError("Payload too short to be a valid encrypted block.")
        
    # 1. Extract headers
    salt = encrypted_payload[:16]
    iv = encrypted_payload[16:32]
    signature = encrypted_payload[32:64]
    ciphertext = encrypted_payload[64:]
    
    # 2. Derive key material using 10,000 iterations of PBKDF2
    derived_key = hashlib.pbkdf2_hmac('sha256', password.encode('utf-8'), salt, 10000, 64)
    aes_key = derived_key[:32]
    hmac_key = derived_key[32:]
    
    # 3. Verify HMAC signature (Encrypt-then-Mac check)
    hmac_input = salt + iv + ciphertext
    expected_sig = hmac.new(hmac_key, hmac_input, hashlib.sha256).digest()
    
    # Constant-time comparison to prevent timing attacks
    if not hmac.compare_digest(signature, expected_sig):
        raise ValueError("Integrity check failed! Incorrect password or corrupted payload.")
        
    # 4. Decrypt AES-256-CBC
    cipher = Cipher(algorithms.AES(aes_key), modes.CBC(iv), backend=default_backend())
    decryptor = cipher.decryptor()
    padded_plaintext = decryptor.update(ciphertext) + decryptor.finalize()
    
    # 5. Remove PKCS7 padding
    unpadder = padding.PKCS7(128).unpadder()
    plaintext_bytes = unpadder.update(padded_plaintext) + unpadder.finalize()
    
    return plaintext_bytes

def bits_to_bytes(bits: list[int]) -> bytes:
    byte_list = []
    for i in range(0, len(bits), 8):
        byte_bits = bits[i : i + 8]
        if len(byte_bits) < 8:
            break
        bit_str = "".join(str(b) for b in byte_bits)
        byte_val = int(bit_str, 2)
        byte_list.append(byte_val)
    return bytes(byte_list)

def extract_bytes_scattered(image_path: str, password: str) -> bytes:
    print(f"Opening stego-image: {image_path}")
    img = Image.open(image_path)
    width, height = img.size
    total_pixels = width * height
    pixels = img.load()
    
    # 1. Re-generate scattered pixel coordinates using password seed
    password_hash = hashlib.sha256(password.encode('utf-8')).digest()
    seed = int.from_bytes(password_hash[:4], byteorder='big')
    
    shuffled_indices = list(range(total_pixels))
    rand = SeededRandom(seed)
    for i in range(total_pixels - 1, 0, -1):
        j = rand.next_range(i + 1)
        shuffled_indices[i], shuffled_indices[j] = shuffled_indices[j], shuffled_indices[i]
        
    # 2. Extract length header (first 32 bits / 4 bytes)
    bits = []
    payload_len_bits = -1
    
    p = 0
    while p < total_pixels:
        pixel_idx = shuffled_indices[p]
        x = pixel_idx % width
        y = pixel_idx // width
        
        pixel_data = pixels[x, y]
        for channel in range(3):
            bits.append(pixel_data[channel] & 1)
            
        if payload_len_bits == -1 and len(bits) >= 32:
            header_bytes = bits_to_bytes(bits[:32])
            payload_len = int.from_bytes(header_bytes, byteorder='big')
            
            # Bounds check
            max_capacity = (total_pixels * 3) // 8 - 4
            if payload_len <= 0 or payload_len > max_capacity:
                raise ValueError("No valid hidden payload found, or incorrect scattering key.")
            payload_len_bits = payload_len * 8
            print(f"Extracted payload length header: {payload_len} bytes")
            
        if payload_len_bits != -1 and len(bits) >= 32 + payload_len_bits:
            break
        p += 1
        
    if payload_len_bits == -1 or len(bits) < 32 + payload_len_bits:
        raise ValueError("Failed to extract full stego payload.")
        
    return bits_to_bytes(bits[32 : 32 + payload_len_bits])

def main():
    infected_image = "sample_secure.png"
    password = "MySuperSecretPassword"
    
    if not os.path.exists(infected_image):
        print(f"Please run step5_encrypt_hide.py first to generate '{infected_image}'!")
        return
        
    try:
        # 1. Extract bytes from scattered LSBs
        payload_bytes = extract_bytes_scattered(infected_image, password)
        
        # 2. Decrypt and verify
        decrypted_payload = decrypt_hardened(payload_bytes, password)
        
        # 3. Unpackage typemarkered payload (typemarker=0 for text)
        typemarker = decrypted_payload[0]
        if typemarker == 0:
            decrypted_message = decrypted_payload[1:].decode('utf-8')
            print("\n--- Decryption Successful! ---")
            print(f"Decrypted Message: \"{decrypted_message}\"")
            print("------------------------------\n")
        else:
            print(f"Decrypted successfully, but payload is of non-text file type (typemarker={typemarker}).")
            
    except Exception as e:
        print("\nDecryption failed! The key/scattering options did not match or payload was corrupted.")
        print(f"Details: {e}\n")

if __name__ == "__main__":
    main()
