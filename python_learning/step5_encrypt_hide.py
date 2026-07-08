# ==============================================================================
# Step 5: Hardened Encryption & Seeded Pixel Scattering (Encryption Script)
# ==============================================================================
# This script aligns with our production Flutter StegSecure engine:
# 1. Derives 64-byte key material using 10,000 iterations of PBKDF2-HMAC-SHA256.
# 2. Encrypts payload with AES-256-CBC.
# 3. Computes HMAC-SHA256 for Encrypt-then-Mac verification.
# 4. Packages text payload: [1 byte typemarker=0] + [UTF-8 String bytes].
# 5. Encrypted block structure: [16 bytes Salt] + [16 bytes IV] + [32 bytes HMAC] + [Ciphertext].
# 6. Seeds LCG to generate shuffled indices, scattering payload bits out of order.
# ==============================================================================

import os
import sys
import hashlib
import hmac
import subprocess

try:
    from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
    from cryptography.hazmat.primitives import padding
    from cryptography.hazmat.backends import default_backend
except ImportError:
    print("Installing 'cryptography' library required for AES...")
    subprocess.check_call([sys.executable, "-m", "pip", "install", "cryptography"])
    from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
    from cryptography.hazmat.primitives import padding
    from cryptography.hazmat.backends import default_backend

from PIL import Image

class SeededRandom:
    """Linear Congruential Generator (LCG) mirroring Dart implementation."""
    def __init__(self, seed: int):
        self._state = seed & 0xFFFFFFFF

    def next_int(self) -> int:
        self._state = (1664525 * self._state + 1013904223) & 0xFFFFFFFF
        return self._state

    def next_range(self, max_val: int) -> int:
        if max_val <= 0:
            return 0
        return self.next_int() % max_val

def encrypt_hardened(plain_bytes: bytes, password: str) -> bytes:
    """Encrypts bytes using PBKDF2-HMAC-SHA256 and AES-256-CBC with HMAC signature."""
    # 1. Random 16-byte salt
    salt = os.urandom(16)
    
    # 2. Derive 64-byte key (32 bytes AES, 32 bytes HMAC)
    derived_key = hashlib.pbkdf2_hmac('sha256', password.encode('utf-8'), salt, 10000, 64)
    aes_key = derived_key[:32]
    hmac_key = derived_key[32:]
    
    # 3. Random 16-byte IV
    iv = os.urandom(16)
    
    # 4. PKCS7 padding
    padder = padding.PKCS7(128).padder()
    padded_data = padder.update(plain_bytes) + padder.finalize()
    
    # 5. Encrypt
    cipher = Cipher(algorithms.AES(aes_key), modes.CBC(iv), backend=default_backend())
    encryptor = cipher.encryptor()
    ciphertext = encryptor.update(padded_data) + encryptor.finalize()
    
    # 6. Compute HMAC-SHA256 signature over [Salt] + [IV] + [Ciphertext]
    hmac_input = salt + iv + ciphertext
    signature = hmac.new(hmac_key, hmac_input, hashlib.sha256).digest()
    
    # Combined payload: [Salt] + [IV] + [HMAC] + [Ciphertext]
    return salt + iv + signature + ciphertext

def bytes_to_bits(data: bytes) -> list[int]:
    bits = []
    for byte in data:
        bits.extend([int(b) for b in format(byte, '08b')])
    return bits

def inject_bytes_scattered(image_path: str, payload: bytes, output_path: str, password: str):
    img = Image.open(image_path)
    if img.mode not in ('RGB', 'RGBA'):
        img = img.convert("RGB")
        
    width, height = img.size
    total_pixels = width * height
    pixels = img.load()
    
    # 1. Setup 4-byte length prefix + payload
    payload_len = len(payload)
    length_header = payload_len.to_bytes(4, byteorder='big')
    full_data = length_header + payload
    
    bits = bytes_to_bits(full_data)
    bit_len = len(bits)
    
    available_bits = total_pixels * 3
    if bit_len > available_bits:
        raise ValueError(f"Image too small! Needs {bit_len} bits, has {available_bits} bits.")
        
    # 2. Derive seed from password for index shuffling
    password_hash = hashlib.sha256(password.encode('utf-8')).digest()
    seed = int.from_bytes(password_hash[:4], byteorder='big')
    
    # Generate shuffled pixel traversal indices
    shuffled_indices = list(range(total_pixels))
    rand = SeededRandom(seed)
    for i in range(total_pixels - 1, 0, -1):
        j = rand.next_range(i + 1)
        shuffled_indices[i], shuffled_indices[j] = shuffled_indices[j], shuffled_indices[i]
        
    # 3. Inject bits using shuffled coordinates
    bit_index = 0
    p = 0
    while bit_index < bit_len and p < total_pixels:
        pixel_idx = shuffled_indices[p]
        x = pixel_idx % width
        y = pixel_idx // width
        
        pixel_data = list(pixels[x, y])
        for channel in range(3):
            if bit_index < bit_len:
                pixel_data[channel] = (pixel_data[channel] & ~1) | bits[bit_index]
                bit_index += 1
                
        pixels[x, y] = tuple(pixel_data)
        p += 1
        
    img.save(output_path, format="PNG")
    print(f"Saved secure stego-image with scattered bits to: {output_path}")

def main():
    cover_image = "sample.png"
    output_image = "sample_secure.png"
    
    secret_text = "Top Secret: The launch codes are 4-8-15-16-23-42"
    password = "MySuperSecretPassword"
    
    if not os.path.exists(cover_image):
        print("Please run step1_rgb.py first to generate sample.png cover!")
        return
        
    print(f"Original text: \"{secret_text}\"")
    print(f"Password key:  \"{password}\"")
    
    # 1. Package text (typemarker=0)
    plain_payload = b"\x00" + secret_text.encode('utf-8')
    
    # 2. Hardened Encrypt-then-Mac
    encrypted_data = encrypt_hardened(plain_payload, password)
    
    # 3. Inject using LCG scattering
    inject_bytes_scattered(cover_image, encrypted_data, output_image, password)
    print("Hardened encryption and bit scattering successful!\n")

if __name__ == "__main__":
    main()
