const std = @import("std");

pub const Stack = struct {
    memory: []u16,
    byte_view: []u8,
    pointer: usize,

    pub fn push(self: *Stack, value: u16) void {
        self.memory[self.pointer] = value;
        self.pointer += 1;
    }

    pub fn pop(self: *Stack) u16 {
        self.pointer -= 1;
        return self.memory[self.pointer];
    }

    pub fn new(allocator: std.mem.Allocator) Stack {
        const memory = allocator.alloc(u16, 48) catch unreachable;
        return Stack{
            .memory = memory,
            .byte_view = @ptrCast(memory),
            .pointer = 0,
        };
    }

    pub fn clear(self: *Stack) void {
        self.pointer = 0;
    }

    pub fn deinit(self: *Stack, allocator: std.mem.Allocator) void {
        allocator.free(self.memory);
    }
};

pub const FONT_SET: [80]u8 = .{
    0xF0, 0x90, 0x90, 0x90, 0xF0, // 0
    0x20, 0x60, 0x20, 0x20, 0x70, // 1
    0xF0, 0x10, 0xF0, 0x80, 0xF0, // 2
    0xF0, 0x10, 0xF0, 0x10, 0xF0, // 3
    0x90, 0x90, 0xF0, 0x10, 0x10, // 4
    0xF0, 0x80, 0xF0, 0x10, 0xF0, // 5
    0xF0, 0x80, 0xF0, 0x90, 0xF0, // 6
    0xF0, 0x10, 0x20, 0x40, 0x40, // 7
    0xF0, 0x90, 0xF0, 0x90, 0xF0, // 8
    0xF0, 0x90, 0xF0, 0x10, 0xF0, // 9
    0xF0, 0x90, 0xF0, 0x90, 0x90, // A
    0xE0, 0x90, 0xE0, 0x90, 0xE0, // B
    0xF0, 0x80, 0x80, 0x80, 0xF0, // C
    0xE0, 0x90, 0x90, 0x90, 0xE0, // D
    0xF0, 0x80, 0xF0, 0x80, 0xF0, // E
    0xF0, 0x80, 0xF0, 0x80, 0x80, // F
};

pub const Reserved = struct {
    memory: []u8,

    pub fn new(allocator: std.mem.Allocator) Reserved {
        const memory = allocator.alloc(u8, 512) catch unreachable;
        std.mem.copyForwards(u8, memory[0x0050..], &FONT_SET);
        return Reserved{
            .memory = memory,
        };
    }

    pub fn deinit(self: *Reserved, allocator: std.mem.Allocator) void {
        allocator.free(self.memory);
    }
};

pub const Program = struct {
    memory: []u8,

    pub fn new(allocator: std.mem.Allocator) Program {
        return Program{
            .memory = allocator.alloc(u8, 3232) catch unreachable,
        };
    }

    pub fn load(self: *Program, data: []const u8) !void {
        if (data.len > self.memory.len) {
            return MapperError.DataTooLarge;
        }
        std.mem.copyForwards(u8, self.memory, data);
    }

    pub fn loadFromFile(self: *Program, path: []const u8) !void {
        const file = try std.fs.cwd().openFile(path, .{});
        defer file.close();

        const info = try file.stat();
        if (info.size > self.memory.len) {
            return MapperError.DataTooLarge;
        }

        const rom_len: usize = @intCast(info.size);
        const read_bytes = try file.readAll(self.memory[0..rom_len]);
        if (read_bytes != rom_len) {
            return error.UnexpectedEndOfFile;
        }

        @memset(self.memory[read_bytes..], 0);
    }

    pub fn deinit(self: *Program, allocator: std.mem.Allocator) void {
        allocator.free(self.memory);
    }
};

pub const Framebuffer = struct {
    memory: []u8,
    bit_view: []u1,

    pub fn new(allocator: std.mem.Allocator) Framebuffer {
        const memory = allocator.alloc(u8, 256) catch unreachable;
        for (memory) |*b| {
            b.* = 0;
        }
        return Framebuffer{
            .memory = memory,
            .bit_view = @ptrCast(memory),
        };
    }

    pub fn deinit(self: *Framebuffer, allocator: std.mem.Allocator) void {
        allocator.free(self.memory);
    }
};

const MapperError = error{
    InvalidAddress,
    DataTooLarge,
};

pub const Mapper = struct {
    reserved: Reserved,
    program: Program,
    stack: Stack,
    framebuffer: Framebuffer,

    pub fn new(allocator: std.mem.Allocator) Mapper {
        return Mapper{
            .reserved = Reserved.new(allocator),
            .program = Program.new(allocator),
            .stack = Stack.new(allocator),
            .framebuffer = Framebuffer.new(allocator),
        };
    }

    pub fn deinit(self: *Mapper, allocator: std.mem.Allocator) void {
        self.reserved.deinit(allocator);
        self.program.deinit(allocator);
        self.stack.deinit(allocator);
        self.framebuffer.deinit(allocator);
    }

    pub fn readByte(self: *Mapper, address: u16) !u8 {
        switch (address) {
            0x0000...0x01FF => return self.reserved.memory[address],
            0x0200...0x0E9F => return self.program.memory[address - 0x0200],
            0x0EA0...0x0EFF => return self.stack.byte_view[address - 0x0EA0],
            0x0F00...0x0FFF => return self.framebuffer.memory[address - 0x0F00],
            else => return MapperError.InvalidAddress,
        }
    }

    pub fn writeByte(self: *Mapper, address: u16, value: u8) !void {
        switch (address) {
            0x0000...0x01FF => self.reserved.memory[address] = value,
            0x0200...0x0E9F => self.program.memory[address - 0x0200] = value,
            0x0EA0...0x0EFF => self.stack.byte_view[address - 0x0EA0] = value,
            0x0F00...0x0FFF => self.framebuffer.memory[address - 0x0F00] = value,
            else => return MapperError.InvalidAddress,
        }
    }
};

test "test mapping" {
    const allocator = std.testing.allocator;
    var mapper = Mapper.new(allocator);
    defer mapper.deinit(allocator);
    try mapper.writeByte(0x000A, 0x55);
    const val = try mapper.readByte(0x000A);
    try std.testing.expect(val == 0x55);

    try mapper.writeByte(0x0200, 0xAA);
    const val2 = try mapper.readByte(0x0200);
    try std.testing.expect(val2 == 0xAA);

    try mapper.writeByte(0x0EA0, 0xFF);
    const val3 = try mapper.readByte(0x0EA0);
    try std.testing.expect(val3 == 0xFF);

    try mapper.writeByte(0x0F00, 0x11);
    const val4 = try mapper.readByte(0x0F00);
    try std.testing.expect(val4 == 0x11);
}
