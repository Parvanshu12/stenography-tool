# ==============================================================================
# Step 3: LSB (Least Significant Bit) Injection
# ==============================================================================
# This script implements the core logic of Steganography:
# 1. Take a secret message.
# 2. Add a special "end of message" delimiter (a null character '\x00') so the 
#    extractor knows when to stop reading.
# 3. Convert it to binary (bits).
# 4. Open a clean PNG cover image.
# 5. Modify the Least Significant Bit (LSB) of each pixel's RGB channel to store the message bits.
# 6. Save the new stego-image.
#
# Bitwise Concept:
# - An integer like 255 is binary '11111111'.
# - If we change the last bit (LSB) to 0, it becomes '11111110' (254).
# - This is a change of 1/255th of the intensity, which is completely invisible to human eyes!
# ==============================================================================

import os
from PIL import Image

def modify_lsb(color_value: int, bit: int) -> int:
    """
    Modifies the Least Significant Bit (LSB) of an 8-bit color value.
    
    Arguments:
    - color_value: An integer from 0 to 255 (e.g., the Red value of a pixel).
    - bit: The bit we want to hide (0 or 1).
    
    How it works using Bitwise Operations:
    1. color_value & ~1 (Bitwise AND with a mask):
       ~1 in binary is ...11111110.
       Performing a bitwise AND between color_value and ...11111110 clears the
       last bit of color_value to 0, leaving all other bits unchanged.
    2. | bit (Bitwise OR):
       Performing a bitwise OR with our secret bit (0 or 1) writes that bit
       into the newly cleared last position.
    """
    # Clear the last bit, then OR it with our secret bit
    new_value = (color_value & ~1) | bit
    return new_value

def inject_message(image_path: str, secret_text: str, output_path: str):
    """
    Hides a secret text message inside the pixels of an image.
    """
    print(f"Opening cover image: {image_path}")
    img = Image.open(image_path)
    
    # We must operate on an RGB or RGBA image
    if img.mode not in ('RGB', 'RGBA'):
        print(f"Converting image mode from {img.mode} to RGB...")
        img = img.convert("RGB")
        
    # Get the image dimensions
    width, height = img.size
    total_pixels = width * height
    
    # Calculate how many bits we can store.
    # Each pixel has 3 color channels (Red, Green, Blue).
    # Therefore, each pixel can hold 3 bits of data.
    available_bits = total_pixels * 3
    
    # We append a null character '\x00' as a sentinel to denote the end of our secret message.
    # When reading the image later, if we see a full byte (8 bits) of 0s, we know we are done!
    delimited_text = secret_text + "\x00"
    
    # Convert text to binary (bits)
    binary_bits = []
    for char in delimited_text:
        char_code = ord(char)
        # Convert character code to 8 binary bits (e.g., 65 -> [0,1,0,0,0,0,0,1])
        bits = [int(bit) for bit in format(char_code, '08b')]
        binary_bits.extend(bits)
        
    required_bits = len(binary_bits)
    print(f"Secret message: '{secret_text}' ({len(secret_text)} characters)")
    print(f"Required bits to store (including delimiter): {required_bits} bits")
    print(f"Available storage in this image: {available_bits} bits")
    
    if required_bits > available_bits:
        raise ValueError(f"Error: Message is too large for this image! Needs {required_bits} bits, but image only has {available_bits} bits.")
        
    # Load pixels to modify them
    # img.load() allows fast reading and writing of pixels
    pixels = img.load()
    
    bit_index = 0
    message_len = len(binary_bits)
    
    # Loop through every pixel in the grid
    for y in range(height):
        for x in range(width):
            if bit_index >= message_len:
                break
                
            # Read current RGB/RGBA values
            pixel_data = list(pixels[x, y]) # e.g. [R, G, B] or [R, G, B, A]
            
            # Modify the RGB values (channels 0, 1, 2)
            # We skip channel 3 (Alpha) if it exists, to keep it simple.
            for channel in range(3):
                if bit_index < message_len:
                    current_val = pixel_data[channel]
                    secret_bit = binary_bits[bit_index]
                    
                    # Inject the secret bit into the LSB
                    new_val = modify_lsb(current_val, secret_bit)
                    pixel_data[channel] = new_val
                    
                    bit_index += 1
            
            # Put the modified pixel back into the image.
            # Convert back to tuple since Pillow expects tuples.
            pixels[x, y] = tuple(pixel_data)
            
        if bit_index >= message_len:
            break
            
    # CRITICAL: We MUST save the image as a lossless format (PNG or BMP).
    # JPEG uses lossy compression, which alters pixel values slightly to save file space.
    # This slight alteration destroys our hidden LSBs! PNG preserves pixels exactly.
    img.save(output_path, format="PNG")
    print(f"Success! Hiding completed. Stego-image saved to: {output_path}\n")

def main():
    cover_image = "sample.png"
    output_image = "sample_infected.png"
    secret_msg = "Hello from the hidden world! Steganography works!"
    
    # Ensure cover image exists
    if not os.path.exists(cover_image):
        print("Please run step1_rgb.py first to generate the sample cover image!")
        return
        
    try:
        inject_message(cover_image, secret_msg, output_image)
    except Exception as e:
        print(f"An error occurred: {e}")

if __name__ == "__main__":
    main()
