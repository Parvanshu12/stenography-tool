# ==============================================================================
# Step 2: Binary Conversion
# ==============================================================================
# In computer memory, everything—including text—is stored as bits (0s and 1s).
# To hide a secret message inside an image's pixels (which are numbers),
# we must first convert the text message into a long sequence of bits.
#
# This script demonstrates:
# 1. How to convert a text string into a string of binary digits (1s and 0s).
# 2. How to take a string of binary digits and convert it back into readable text.
# ==============================================================================

def text_to_binary(text: str) -> str:
    """
    Converts a plain text string into a continuous string of binary digits.
    
    Each character is converted to its 8-bit binary equivalent (ASCII / UTF-8).
    For example: 'A' -> ASCII 65 -> Binary '01000001'.
    """
    binary_string = ""
    
    for char in text:
        # 1. ord(char) gets the unicode integer code point of the character.
        #    Example: ord('A') -> 65
        char_code = ord(char)
        
        # 2. format(char_code, '08b') converts the integer code point into a
        #    binary representation ('b') padded with leading zeros to be exactly 
        #    8 bits wide ('08').
        #    Example: format(65, '08b') -> '01000001'
        char_binary = format(char_code, '08b')
        
        # 3. Concatenate each 8-bit binary representation together.
        binary_string += char_binary
        
        # Print debug info for learning
        print(f"  Character '{char}' -> Unicode Code {char_code:3} -> Binary {char_binary}")
        
    return binary_string

def binary_to_text(binary_str: str) -> str:
    """
    Converts a string of binary digits (1s and 0s) back into plain text.
    
    We read the binary string 8 bits (1 byte) at a time, convert each block
    back to an integer, and then convert that integer back to its character.
    """
    # Ensure our binary string has a length that is a multiple of 8
    if len(binary_str) % 8 != 0:
        print(f"Warning: Binary string length ({len(binary_str)}) is not a multiple of 8. It may be truncated.")
    
    text = ""
    
    # Loop over the string in steps of 8
    for i in range(0, len(binary_str), 8):
        # Extract an 8-bit chunk (1 byte)
        # Example: if i=0, chunk = binary_str[0:8]
        byte_chunk = binary_str[i : i + 8]
        
        # If the chunk is less than 8 bits (trailing leftover bits), skip it
        if len(byte_chunk) < 8:
            break
            
        # 1. int(byte_chunk, 2) converts the binary string base 2 ('2') to a base 10 integer.
        #    Example: int('01000001', 2) -> 65
        char_code = int(byte_chunk, 2)
        
        # 2. chr(char_code) converts the Unicode code point integer back to a character.
        #    Example: chr(65) -> 'A'
        char = chr(char_code)
        
        text += char
        
    return text

def main():
    secret_message = "Secret"
    print(f"Original Text Message: \"{secret_message}\"\n")
    
    # Convert Text to Binary
    print("--- Converting Text to Binary ---")
    binary_result = text_to_binary(secret_message)
    print(f"\nResulting Binary String (length {len(binary_result)} bits):")
    print(binary_result)
    print("---------------------------------\n")
    
    # Convert Binary back to Text
    print("--- Converting Binary Back to Text ---")
    reconstructed_text = binary_to_text(binary_result)
    print(f"Reconstructed Message: \"{reconstructed_text}\"")
    print("--------------------------------------\n")
    
    # Quick sanity check
    assert secret_message == reconstructed_text, "Error: The reconstructed text did not match the original!"
    print("Success: Binary conversion is perfectly reversible!")

if __name__ == "__main__":
    main()
