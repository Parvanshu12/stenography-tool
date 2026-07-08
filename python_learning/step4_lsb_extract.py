# ==============================================================================
# Step 4: LSB (Least Significant Bit) Extraction
# ==============================================================================
# This script is the reverse of Step 3:
# 1. Open the "infected" stego-image (PNG).
# 2. Loop through the pixels and extract the last bit (LSB) of each R, G, B color channel.
# 3. Group the extracted bits into 8-bit bytes.
# 4. Convert each byte back to a character.
# 5. Stop when we encounter the null delimiter byte '\x00' (00000000).
#
# Bitwise Extraction Concept:
# - To get the last bit of a number, we do a Bitwise AND with 1 (value & 1).
# - Example: 254 (11111110) & 1 (00000001) -> 0.
# - Example: 255 (11111111) & 1 (00000001) -> 1.
# ==============================================================================

import os
from PIL import Image

def extract_message(image_path: str) -> str:
    """
    Extracts a hidden steganographic message from a PNG image.
    """
    print(f"Opening stego-image: {image_path}")
    if not os.path.exists(image_path):
        raise FileNotFoundError(f"Image not found: {image_path}")
        
    img = Image.open(image_path)
    width, height = img.size
    pixels = img.load()
    
    extracted_bits = []
    current_byte_bits = []
    extracted_chars = []
    
    # Loop through all pixels in the exact same order as injection (top-to-bottom, left-to-right)
    for y in range(height):
        for x in range(width):
            pixel_data = pixels[x, y] # (R, G, B) or (R, G, B, A)
            
            # Read channels R, G, B (indices 0, 1, 2)
            for channel in range(3):
                color_val = pixel_data[channel]
                
                # Extract the Least Significant Bit (value & 1)
                lsb = color_val & 1
                current_byte_bits.append(lsb)
                
                # Once we have 8 bits, we have completed 1 byte!
                if len(current_byte_bits) == 8:
                    # Convert list of 8 bits to a single integer
                    # Example: [0, 1, 0, 0, 0, 0, 0, 1] -> "01000001" -> 65
                    bit_string = "".join(str(b) for b in current_byte_bits)
                    char_code = int(bit_string, 2)
                    
                    # Check for our delimiter: the null character '\x00' (integer code 0)
                    if char_code == 0:
                        print(f"Found end-of-message delimiter (NULL byte) at character index {len(extracted_chars)}!")
                        # We return the compiled string and terminate extraction
                        return "".join(extracted_chars)
                        
                    # Convert code point to character and store it
                    char = chr(char_code)
                    extracted_chars.append(char)
                    
                    # Clear the list to start gathering bits for the next byte
                    current_byte_bits = []
                    
    # If we finished scanning the whole image without finding '\x00'
    print("Warning: Finished scanning the entire image but did not find a NULL delimiter.")
    return "".join(extracted_chars)

def main():
    infected_image = "sample_infected.png"
    
    if not os.path.exists(infected_image):
        print(f"Please run step3_lsb_inject.py first to generate '{infected_image}'!")
        return
        
    try:
        secret_message = extract_message(infected_image)
        print("\n--- Extracted Secret Message ---")
        print(f"\"{secret_message}\"")
        print("--------------------------------\n")
    except Exception as e:
        print(f"An error occurred: {e}")

if __name__ == "__main__":
    main()
