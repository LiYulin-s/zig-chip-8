const std = @import("std");
const instruction = @import("instruction.zig");
const mapper = @import("../mapper/mapper.zig");

const CpuError = error{
    InvalidOperationCode,
    InvalidRegister,
};

const HaltState = union(enum) {
    Running,
    WaitingForKey: u8, // Register to store the key
};

pub const Cpu = struct {
    registers: [16]u8,
    mapper: *mapper.Mapper,
    program_counter: u16,
    current_operation: instruction.Instruction,
    index_register: u16,
    delay_timer: u8,
    sound_timer: u8,
    key_state: [16]bool,
    random: std.Random.DefaultPrng,

    halt: HaltState,

    pub fn new(map: *mapper.Mapper) Cpu {
        return Cpu{
            .registers = [_]u8{0} ** 16,
            .mapper = map,
            .program_counter = 0x200,
            .current_operation = instruction.Instruction{ .CLEAR = {} },
            .index_register = 0,
            .delay_timer = 0,
            .sound_timer = 0,
            .key_state = [_]bool{false} ** 16,
            .random = std.Random.DefaultPrng.init(0),
            .halt = .{ .Running = {} },
        };
    }

    fn clear(self: *Cpu) void {
        // Clear the screen by setting framebuffer to 0
        for (0..256) |i| {
            self.mapper.framebuffer.memory[i] = 0;
        }
    }

    fn ret(self: *Cpu) void {
        self.program_counter = self.mapper.stack.pop();
    }

    fn call(self: *Cpu, address: u16) void {
        self.mapper.stack.push(self.program_counter);
        self.program_counter = address;
    }

    fn neqx(self: *Cpu, register_x: u8, value: u8) void {
        if (self.registers[register_x] != value) {
            self.program_counter += 2;
        }
    }

    fn eqx(self: *Cpu, register_x: u8, value: u8) void {
        if (self.registers[register_x] == value) {
            self.program_counter += 2;
        }
    }

    fn neqxy(self: *Cpu, register_x: u8, register_y: u8) void {
        if (self.registers[register_x] != self.registers[register_y]) {
            self.program_counter += 2;
        }
    }

    fn setx(self: *Cpu, register_x: u8, value: u8) void {
        self.registers[register_x] = value;
    }

    fn addx(self: *Cpu, register_x: u8, value: u8) void {
        // 7XNN instruction does not affect VF flag
        self.registers[register_x] +%= value;
    }

    fn setxy(self: *Cpu, register_x: u8, register_y: u8) void {
        self.registers[register_x] = self.registers[register_y];
    }

    fn orxy(self: *Cpu, register_x: u8, register_y: u8) void {
        self.registers[register_x] |= self.registers[register_y];
        self.registers[0xF] = 0;
    }

    fn andxy(self: *Cpu, register_x: u8, register_y: u8) void {
        self.registers[register_x] &= self.registers[register_y];
        self.registers[0xF] = 0;
    }

    fn xorxy(self: *Cpu, register_x: u8, register_y: u8) void {
        self.registers[register_x] ^= self.registers[register_y];
        self.registers[0xF] = 0;
    }

    fn addxy(self: *Cpu, register_x: u8, register_y: u8) void {
        const res = @addWithOverflow(self.registers[register_x], self.registers[register_y]);
        self.registers[register_x] = res[0];
        self.registers[0xF] = @intCast(res[1]);
    }

    fn subxy(self: *Cpu, register_x: u8, register_y: u8) void {
        const vx = self.registers[register_x];
        const vy = self.registers[register_y];
        self.registers[register_x] = vx -% vy;
        self.registers[0xF] = if (vx >= vy) 1 else 0;
    }

    fn shrxy(self: *Cpu, register_x: u8, register_y: u8) void {
        _ = register_y; // Unused parameter
        const vx = self.registers[register_x];
        self.registers[0xF] = vx & 0x01;
        self.registers[register_x] = vx >> 1;
    }

    fn subnxy(self: *Cpu, register_x: u8, register_y: u8) void {
        const vx = self.registers[register_x];
        const vy = self.registers[register_y];
        self.registers[register_x] = vy -% vx;
        self.registers[0xF] = if (vy >= vx) 1 else 0;
    }

    fn shlxy(self: *Cpu, register_x: u8, register_y: u8) void {
        _ = register_y; // Unused parameter
        const vx = self.registers[register_x];
        self.registers[0xF] = (vx & 0x80) >> 7;
        self.registers[register_x] = vx << 1;
    }

    fn eqxy(self: *Cpu, register_x: u8, register_y: u8) void {
        if (self.registers[register_x] == self.registers[register_y]) {
            self.program_counter += 2;
        }
    }

    fn jump(self: *Cpu, address: u16) void {
        self.program_counter = address;
    }

    fn seti(self: *Cpu, address: u16) void {
        self.index_register = address;
    }

    fn jumpzero(self: *Cpu, address: u16) void {
        self.program_counter = address + self.registers[0];
    }

    fn randx(self: *Cpu, register_x: u8, mask: u8) void {
        const random_byte = self.random.random().int(u8);
        self.registers[register_x] = random_byte & mask;
    }

    fn spritexy(self: *Cpu, register_x: u8, register_y: u8, height: u8) !void {
        const x = self.registers[register_x] % 64;
        const y = self.registers[register_y] % 32;
        self.registers[0xF] = 0;

        for (0..height) |row| {
            const sprite_byte = try self.mapper.readByte(self.index_register + @as(u16, @intCast(row)));
            const py = (y + @as(u8, @intCast(row))) % 32;

            for (0..8) |col| {
                const px = (x + @as(u8, @intCast(col))) % 64;
                const sprite_pixel = (sprite_byte >> @intCast(7 - col)) & 0x01;

                if (sprite_pixel == 1) {
                    const fb_index = py * 8 + px / 8;
                    const bit_index = @as(u3, @intCast(px % 8));
                    const current_pixel = (self.mapper.framebuffer.memory[fb_index] >> (7 - bit_index)) & 0x01;

                    if (current_pixel == 1) {
                        self.registers[0xF] = 1;
                    }

                    self.mapper.framebuffer.memory[fb_index] ^= @as(u8, 1) << (7 - bit_index);
                }
            }
        }
    }

    fn skipkeyx(self: *Cpu, register_x: u8) void {
        const key = self.registers[register_x] & 0x0F;
        if (self.key_state[key]) {
            self.program_counter += 2;
        }
    }

    fn noskipkeyx(self: *Cpu, register_x: u8) void {
        const key = self.registers[register_x] & 0x0F;
        if (!self.key_state[key]) {
            self.program_counter += 2;
        }
    }

    fn getdelayx(self: *Cpu, register_x: u8) void {
        self.registers[register_x] = self.delay_timer;
    }

    fn waitkeyx(self: *Cpu, register_x: u8) void {
        self.halt = .{ .WaitingForKey = register_x };
    }

    fn setdelayx(self: *Cpu, register_x: u8) void {
        self.delay_timer = self.registers[register_x];
    }

    fn setsoundx(self: *Cpu, register_x: u8) void {
        self.sound_timer = self.registers[register_x];
    }

    fn addix(self: *Cpu, register_x: u8) void {
        const value = self.registers[register_x];
        const sum = self.index_register + @as(u16, value);
        self.registers[0xF] = if (sum > 0x0FFF) 1 else 0;
        self.index_register = sum & 0x0FFF;
    }

    fn getfontx(self: *Cpu, register_x: u8) void {
        // Font sprites are stored at 0x50, each digit is 5 bytes
        const digit = self.registers[register_x] & 0x0F;
        self.index_register = 0x50 + digit * 5;
    }

    fn bcdx(self: *Cpu, register_x: u8) !void {
        const value = self.registers[register_x];
        try self.mapper.writeByte(self.index_register, value / 100);
        try self.mapper.writeByte(self.index_register + 1, (value / 10) % 10);
        try self.mapper.writeByte(self.index_register + 2, value % 10);
    }

    fn savex(self: *Cpu, register_x: u8) !void {
        for (0..register_x + 1) |i| {
            try self.mapper.writeByte(self.index_register + @as(u16, @intCast(i)), self.registers[i]);
        }
        self.index_register += register_x + 1;
    }

    fn loadx(self: *Cpu, register_x: u8) !void {
        for (0..register_x + 1) |i| {
            self.registers[i] = try self.mapper.readByte(self.index_register + @as(u16, @intCast(i)));
        }
        self.index_register += register_x + 1;
    }

    pub fn step(self: *Cpu) !void {
        // Fetch instruction
        const high_byte = try self.mapper.readByte(self.program_counter);
        const low_byte = try self.mapper.readByte(self.program_counter + 1);
        const opcode = (@as(u16, high_byte) << 8) | low_byte;

        // Increment PC
        self.program_counter += 2;

        // Decode and execute
        const instr = try instruction.decodeInstruction(opcode);
        try self.execute(instr);
    }

    pub fn executeInstruction(self: *Cpu, opcode: u16) !void {
        const instr = try instruction.decodeInstruction(opcode);
        try self.execute(instr);
    }

    pub fn execute(self: *Cpu, instr: instruction.Instruction) !void {
        self.current_operation = instr;
        switch (instr) {
            .CLEAR => self.clear(),
            .RETURN => self.ret(),
            .JUMP => |j| self.jump(j.address),
            .CALL => |c| self.call(c.address),
            .NEQX => |n| self.neqx(n.register, n.value),
            .EQX => |e| self.eqx(e.register, e.value),
            .NEQXY => |n| self.neqxy(n.register_x, n.register_y),
            .SETX => |s| self.setx(s.register, s.value),
            .ADDX => |a| self.addx(a.register, a.value),
            .SETXY => |s| self.setxy(s.register_x, s.register_y),
            .ORXY => |o| self.orxy(o.register_x, o.register_y),
            .ANDXY => |a| self.andxy(a.register_x, a.register_y),
            .XORXY => |x| self.xorxy(x.register_x, x.register_y),
            .ADDXY => |a| self.addxy(a.register_x, a.register_y),
            .SUBXY => |s| self.subxy(s.register_x, s.register_y),
            .SHRXY => |s| self.shrxy(s.register_x, s.register_y),
            .SUBNXY => |s| self.subnxy(s.register_x, s.register_y),
            .SHLXY => |s| self.shlxy(s.register_x, s.register_y),
            .EQXY => |e| self.eqxy(e.register_x, e.register_y),
            .SETI => |s| self.seti(s.address),
            .JUMPZERO => |j| self.jumpzero(j.address),
            .RANDX => |r| self.randx(r.register, r.value),
            .SPRITEXY => |s| try self.spritexy(s.register_x, s.register_y, s.height),
            .SKIPKEYX => |s| self.skipkeyx(s.register),
            .NOSKIPKEYX => |n| self.noskipkeyx(n.register),
            .GETDELAYX => |g| self.getdelayx(g.register),
            .WAITKEYX => |w| self.waitkeyx(w.register),
            .SETDELAYX => |s| self.setdelayx(s.register),
            .SETSOUNDX => |s| self.setsoundx(s.register),
            .ADDIX => |a| self.addix(a.register),
            .GETFONTX => |g| self.getfontx(g.register),
            .BCDX => |b| try self.bcdx(b.register),
            .SAVEX => |s| try self.savex(s.register),
            .LOADX => |l| try self.loadx(l.register),
        }
    }

    pub fn updateTimers(self: *Cpu) void {
        if (self.delay_timer > 0) {
            self.delay_timer -= 1;
        }
        if (self.sound_timer > 0) {
            self.sound_timer -= 1;
        }
    }

    pub fn reset(self: *Cpu) void {
        self.registers = [_]u8{0} ** 16;
        self.program_counter = 0x200;
        self.index_register = 0;
        self.delay_timer = 0;
        self.sound_timer = 0;
        self.key_state = [_]bool{false} ** 16;
        self.halt = .{ .Running = {} };
        self.mapper.stack.clear();
        self.clear();
    }
};
