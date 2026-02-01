const cpu = @import("cpu/cpu.zig");
const mapper = @import("mapper/mapper.zig");
const std = @import("std");

pub const Mapper = mapper.Mapper;
pub const Cpu = cpu.Cpu;
pub const rom = @import("rom/rom.zig");

test "CPU 7XNN instruction adds NN to VX" {
    const allocator = std.testing.allocator;
    var mem = mapper.Mapper.new(allocator);
    defer mem.deinit(allocator);
    var cpu_instance = cpu.Cpu.new(&mem);

    cpu_instance.registers[0x1] = 0x10;
    try cpu_instance.executeInstruction(0x7115); // 7XNN where X=1, NN=0x15

    try std.testing.expect(cpu_instance.registers[0x1] == 0x25);

    cpu_instance.registers[0x2] = 0xFF;
    try cpu_instance.executeInstruction(0x7202); // 7XNN where X=2, NN=0x02

    try std.testing.expect(cpu_instance.registers[0x2] == 0x01);
}
