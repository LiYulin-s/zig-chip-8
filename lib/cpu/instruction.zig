pub const Instruction = union(enum) {
    CLEAR: void,
    RETURN: void,
    JUMP: struct {
        address: u16,
    },
    CALL: struct {
        address: u16,
    },
    NEQX: struct {
        register: u8,
        value: u8,
    },
    EQX: struct {
        register: u8,
        value: u8,
    },
    NEQXY: struct {
        register_x: u8,
        register_y: u8,
    },
    SETX: struct {
        register: u8,
        value: u8,
    },
    ADDX: struct {
        register: u8,
        value: u8,
    },
    SETXY: struct {
        register_x: u8,
        register_y: u8,
    },
    ORXY: struct {
        register_x: u8,
        register_y: u8,
    },
    ANDXY: struct {
        register_x: u8,
        register_y: u8,
    },
    XORXY: struct {
        register_x: u8,
        register_y: u8,
    },
    ADDXY: struct {
        register_x: u8,
        register_y: u8,
    },
    SUBXY: struct {
        register_x: u8,
        register_y: u8,
    },
    SHRXY: struct {
        register_x: u8,
        register_y: u8,
    },
    SUBNXY: struct {
        register_x: u8,
        register_y: u8,
    },
    SHLXY: struct {
        register_x: u8,
        register_y: u8,
    },
    EQXY: struct {
        register_x: u8,
        register_y: u8,
    },
    SETI: struct {
        address: u16,
    },
    JUMPZERO: struct {
        address: u16,
    },
    RANDX: struct {
        register: u8,
        value: u8,
    },
    SPRITEXY: struct {
        register_x: u8,
        register_y: u8,
        height: u8,
    },
    SKIPKEYX: struct {
        register: u8,
    },
    NOSKIPKEYX: struct {
        register: u8,
    },
    GETDELAYX: struct {
        register: u8,
    },
    WAITKEYX: struct {
        register: u8,
    },
    SETDELAYX: struct {
        register: u8,
    },
    SETSOUNDX: struct {
        register: u8,
    },
    ADDIX: struct {
        register: u8,
    },
    GETFONTX: struct {
        register: u8,
    },
    BCDX: struct {
        register: u8,
    },
    SAVEX: struct {
        register: u8,
    },
    LOADX: struct {
        register: u8,
    },
};

const DecodeError = error{ InvalidOperationCode, InvalidRegister };

fn decodePrefixZero(opcode: u16) !Instruction {
    const tail = opcode & 0x000F;
    switch (tail) {
        0x0 => return Instruction{ .CLEAR = {} },
        0xE => return Instruction{ .RETURN = {} },
        else => return DecodeError.InvalidOperationCode,
    }
}

fn decodePrefixOne(opcode: u16) !Instruction {
    const addr = opcode & 0x0FFF;
    return Instruction{ .JUMP = .{ .address = addr } };
}

fn decodePrefixTwo(opcode: u16) !Instruction {
    const addr = opcode & 0x0FFF;
    return Instruction{ .CALL = .{ .address = addr } };
}

fn decodePrefixThree(opcode: u16) !Instruction {
    const reg = @as(u8, @intCast((opcode & 0x0F00) >> 8));
    const val = @as(u8, @intCast(opcode & 0x00FF));
    return Instruction{ .EQX = .{ .register = reg, .value = val } };
}

fn decodePrefixFour(opcode: u16) !Instruction {
    const reg = @as(u8, @intCast((opcode & 0x0F00) >> 8));
    const val = @as(u8, @intCast(opcode & 0x00FF));
    return Instruction{ .NEQX = .{ .register = reg, .value = val } };
}

fn decodePrefixFive(opcode: u16) !Instruction {
    const reg_x = @as(u8, @intCast((opcode & 0x0F00) >> 8));
    const reg_y = @as(u8, @intCast((opcode & 0x00F0) >> 4));
    if (opcode & 0x000F != 0) {
        return DecodeError.InvalidOperationCode;
    }
    return Instruction{ .EQXY = .{ .register_x = reg_x, .register_y = reg_y } };
}

fn decodePrefixSix(opcode: u16) !Instruction {
    const reg = @as(u8, @intCast((opcode & 0x0F00) >> 8));
    const val = @as(u8, @intCast(opcode & 0x00FF));
    return Instruction{ .SETX = .{ .register = reg, .value = val } };
}

fn decodePrefixSeven(opcode: u16) !Instruction {
    const reg = @as(u8, @intCast((opcode & 0x0F00) >> 8));
    const val = @as(u8, @intCast(opcode & 0x00FF));
    return Instruction{ .ADDX = .{ .register = reg, .value = val } };
}

fn decodePrefixEight(opcode: u16) !Instruction {
    const reg_x = @as(u8, @intCast((opcode & 0x0F00) >> 8));
    const reg_y = @as(u8, @intCast((opcode & 0x00F0) >> 4));
    const tail = opcode & 0x000F;
    switch (tail) {
        0x0 => return Instruction{ .SETXY = .{ .register_x = reg_x, .register_y = reg_y } },
        0x1 => return Instruction{ .ORXY = .{ .register_x = reg_x, .register_y = reg_y } },
        0x2 => return Instruction{ .ANDXY = .{ .register_x = reg_x, .register_y = reg_y } },
        0x3 => return Instruction{ .XORXY = .{ .register_x = reg_x, .register_y = reg_y } },
        0x4 => return Instruction{ .ADDXY = .{ .register_x = reg_x, .register_y = reg_y } },
        0x5 => return Instruction{ .SUBXY = .{ .register_x = reg_x, .register_y = reg_y } },
        0x6 => return Instruction{ .SHRXY = .{ .register_x = reg_x, .register_y = reg_y } },
        0x7 => return Instruction{ .SUBNXY = .{ .register_x = reg_x, .register_y = reg_y } },
        0xE => return Instruction{ .SHLXY = .{ .register_x = reg_x, .register_y = reg_y } },
        else => return DecodeError.InvalidOperationCode,
    }
}

fn decodePrefixNine(opcode: u16) !Instruction {
    const reg_x = @as(u8, @intCast((opcode & 0x0F00) >> 8));
    const reg_y = @as(u8, @intCast((opcode & 0x00F0) >> 4));
    if (opcode & 0x000F != 0) {
        return DecodeError.InvalidOperationCode;
    }
    return Instruction{ .NEQXY = .{ .register_x = reg_x, .register_y = reg_y } };
}

fn decodePrefixA(opcode: u16) !Instruction {
    const addr = opcode & 0x0FFF;
    return Instruction{ .SETI = .{ .address = addr } };
}

fn decodePrefixB(opcode: u16) !Instruction {
    const addr = opcode & 0x0FFF;
    return Instruction{ .JUMPZERO = .{ .address = addr } };
}

fn decodePrefixC(opcode: u16) !Instruction {
    const reg = @as(u8, @intCast((opcode & 0x0F00) >> 8));
    const val = @as(u8, @intCast(opcode & 0x00FF));
    return Instruction{ .RANDX = .{ .register = reg, .value = val } };
}

fn decodePrefixD(opcode: u16) !Instruction {
    const reg_x = @as(u8, @intCast((opcode & 0x0F00) >> 8));
    const reg_y = @as(u8, @intCast((opcode & 0x00F0) >> 4));
    const height = @as(u8, @intCast(opcode & 0x000F));
    return Instruction{ .SPRITEXY = .{ .register_x = reg_x, .register_y = reg_y, .height = height } };
}

fn decodePrefixE(opcode: u16) !Instruction {
    const reg = @as(u8, @intCast((opcode & 0x0F00) >> 8));
    const tail = opcode & 0x00FF;
    switch (tail) {
        0x9E => return Instruction{ .SKIPKEYX = .{ .register = reg } },
        0xA1 => return Instruction{ .NOSKIPKEYX = .{ .register = reg } },
        else => return DecodeError.InvalidOperationCode,
    }
}

fn decodePrefixF(opcode: u16) !Instruction {
    const reg = @as(u8, @intCast((opcode & 0x0F00) >> 8));
    const tail = opcode & 0x00FF;
    switch (tail) {
        0x07 => return Instruction{ .GETDELAYX = .{ .register = reg } },
        0x0A => return Instruction{ .WAITKEYX = .{ .register = reg } },
        0x15 => return Instruction{ .SETDELAYX = .{ .register = reg } },
        0x18 => return Instruction{ .SETSOUNDX = .{ .register = reg } },
        0x1E => return Instruction{ .ADDIX = .{ .register = reg } },
        0x29 => return Instruction{ .GETFONTX = .{ .register = reg } },
        0x33 => return Instruction{ .BCDX = .{ .register = reg } },
        0x55 => return Instruction{ .SAVEX = .{ .register = reg } },
        0x65 => return Instruction{ .LOADX = .{ .register = reg } },
        else => return DecodeError.InvalidOperationCode,
    }
}

const prefixDecoders = [_]*const fn (u16) DecodeError!Instruction{
    decodePrefixZero,
    decodePrefixOne,
    decodePrefixTwo,
    decodePrefixThree,
    decodePrefixFour,
    decodePrefixFive,
    decodePrefixSix,
    decodePrefixSeven,
    decodePrefixEight,
    decodePrefixNine,
    decodePrefixA,
    decodePrefixB,
    decodePrefixC,
    decodePrefixD,
    decodePrefixE,
    decodePrefixF,
};

pub fn decodeInstruction(opcode: u16) !Instruction {
    const prefix = @as(u8, @intCast((opcode & 0xF000) >> 12));
    const decoder = prefixDecoders[prefix];
    return decoder(opcode);
}

test "test decode" {
    const std = @import("std");
    const instr = try decodeInstruction(0x1234);
    switch (instr) {
        Instruction.JUMP => |j| {
            try std.testing.expect(j.address == 0x234);
        },
        else => try std.testing.expect(false),
    }
}
