# ==============================================================================
# Step 1: Pixels and RGB (Red, Green, Blue)
# ==============================================================================
# This script introduces the core concept of digital images:
# - Images are grids of tiny colored squares called "pixels".
# - Each pixel's color is made by mixing Red, Green, and Blue light.
# - Each color channel has an intensity value from 0 (off) to 255 (full brightness).
#
# To run this script, you will need the Pillow library. Install it using:
#     pip install Pillow
# ==============================================================================

import os
import random
from PIL import Image

def generate_sample_image(filename="sample.png", width=300, height=300):
    """
    Generates a simple, colorful sample PNG image so that this script
    can run immediately even if you don't have a starting image file.
    """
    print(f"Creating a sample image: {filename} ({width}x{height} pixels)...")
    
    # Create a new blank RGB image
    # 'RGB' tells Pillow we want 3 channels (Red, Green, Blue) per pixel
    image = Image.new("RGB", (width, height))
    
    # Load pixel map to manipulate individual pixels
    pixels = image.load()
    
    # Let's fill it with a beautiful color gradient!
    for y in range(height):
        for x in range(width):
            # Calculate red, green, and blue values based on the coordinates.
            # This creates a smooth transition from red-yellow to green-blue.
            r = int((x / width) * 255)
            g = int((y / height) * 255)
            b = 150 # Static value for blue
            
            # Save the color tuple (R, G, B) into the pixel at coordinate (x, y)
            pixels[x, y] = (r, g, b)
            
    # Save the generated image
    image.save(filename)
    print(f"Sample image successfully saved to: {os.path.abspath(filename)}\n")

def main():
    image_path = "sample.png"
    
    # 1. Ensure we have an image to work with
    if not os.path.exists(image_path):
        generate_sample_image(image_path)
        
    # 2. Open the image using Pillow
    print(f"Opening image file: {image_path}...")
    try:
        # Image.open loads the image metadata (size, format)
        img = Image.open(image_path)
        
        # Print image information
        print(f"  - Format: {img.format}")   # e.g., PNG, JPEG
        print(f"  - Size:   {img.size[0]} x {img.size[1]} pixels (Width x Height)")
        print(f"  - Mode:   {img.mode}")     # Should be RGB or RGBA (A is Alpha/transparency)
        
        # 3. Access pixel values at a specific coordinate
        # Coordinates in computer graphics start at (0, 0) at the top-left corner.
        # X goes right, Y goes down.
        
        # Let's pick the exact center pixel of the image
        center_x = img.size[0] // 2
        center_y = img.size[1] // 2
        
        # getpixel() returns a tuple of (R, G, B) color intensities
        rgb_values = img.getpixel((center_x, center_y))
        
        print(f"\nInspecting pixel at center coordinate ({center_x}, {center_y}):")
        print(f"  - Full Pixel Tuple: {rgb_values}")
        print(f"  - Red intensity:    {rgb_values[0]} / 255")
        print(f"  - Green intensity:  {rgb_values[1]} / 255")
        print(f"  - Blue intensity:   {rgb_values[2]} / 255")
        
        # 4. Show how a random pixel can be read
        rand_x = random.randint(0, img.size[0] - 1)
        rand_y = random.randint(0, img.size[1] - 1)
        rand_pixel = img.getpixel((rand_x, rand_y))
        print(f"\nInspecting random pixel at ({rand_x}, {rand_y}):")
        print(f"  - RGB Tuple:        {rand_pixel}")
        
    except Exception as e:
        print(f"Error opening or processing image: {e}")

if __name__ == "__main__":
    main()
