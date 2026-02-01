# The CHIP-8 Architecture

CHIP-8 is a simple, interpreted programming language developed in the 1970s. It was designed to make it easier to create games on early home computers and gaming consoles. Despite its simplicity, CHIP-8 has become a popular choice for learning about emulation and low-level programming due to its straightforward architecture and instruction set.

A basic CHIP-8 system consists of the following components:
1. **Memory**: CHIP-8 has 4KB of memory, with the first 512 bytes (0x000 to 0x1FF) reserved for the interpreter. Programs typically start at memory location 0x200.
2. **Registers**: There are 16 general-purpose 8-bit registers (V0 to VF). The VF register is often used as a flag for certain operations.
3. **Index Register**: A 16-bit register (I) used to store memory addresses.
4. **Program Counter**: A 16-bit register (PC) that points to the current instruction in memory.
5. **Stack**: A stack used to store return addresses when subroutines are called. CHIP-8 supports up to 16 levels of nested subroutines.
6. **Timers**: Two timers, a delay timer and a sound timer, both of which count down at a rate of 60Hz.
7. **Input**: A hexadecimal keypad with 16 keys (0 to F).
8. **Display**: A monochrome display with a resolution of 64x32 pixels.