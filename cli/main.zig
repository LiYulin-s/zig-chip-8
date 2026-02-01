const std = @import("std");
const cli = @import("cli");
const zig_chip_8 = @import("zig_chip_8");
const chameleon = @import("chameleon");
const mibu = @import("mibu");

var config = struct {
    rom_path: []u8 = "",
    frame_rate: u32 = 30,
    sound: bool = true,
}{};

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const allocator = gpa.allocator();
    var r = try cli.AppRunner.init(allocator);

    const app = cli.App{ .command = cli.Command{
        .name = "zig-chip-8",
        .description = .{
            .detailed = "An emulator for the CHIP-8 programming language",
            .one_line = "An emulator for the CHIP-8 programming language",
        },
        .options = try r.allocOptions(&.{
            .{
                .long_name = "rom",
                .required = true,
                .help = "path to the ROM file to load",
                .value_ref = r.mkRef(&config.rom_path),
            },
            .{
                .long_name = "frame-rate",
                .help = "set the emulation frame rate",
                .value_ref = r.mkRef(&config.frame_rate),
            },
            .{
                .long_name = "sound",
                .help = "enable sound",
                .value_ref = r.mkRef(&config.sound),
            },
        }),
        .target = cli.CommandTarget{
            .action = cli.CommandAction{ .exec = runChip8 },
        },
    } };
    return r.run(&app);
}

fn runChip8() !void {
    const keymap = [_]u21{
        'x',
        '1',
        '2',
        '3',
        'q',
        'w',
        'e',
        'r',
        'a',
        's',
        'd',
        'f',
        'z',
        'x',
        'c',
        'v',
    };

    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const allocator = gpa.allocator();

    var stdout_buffer: [1]u8 = undefined;
    var stdout_file = std.fs.File.stdout();
    const stdin_file = std.fs.File.stdin();
    var stdout_writer = stdout_file.writer(&stdout_buffer);
    var writer = &stdout_writer.interface;

    var memory = zig_chip_8.Mapper.new(allocator);
    defer memory.deinit(allocator);
    var cpu_instance = zig_chip_8.Cpu.new(&memory);
    if (config.rom_path.len != 0) {
        try memory.program.loadFromFile(config.rom_path);
    } else {
        try memory.program.load(zig_chip_8.rom.pong);
    }
    var rt = try mibu.term.enableRawMode(stdin_file.handle);
    var should_exit: bool = false;
    var timer = try std.time.Timer.start();
    while (!should_exit) {
        try mibu.clear.all(writer);
        switch (cpu_instance.halt) {
            .Running => {
                for (0..600 / config.frame_rate) |_| {
                    try cpu_instance.step();
                    cpu_instance.updateTimers();
                }
            },
            .WaitingForKey => |reg| {
                const event = try mibu.events.next(stdin_file);
                switch (event) {
                    .key => |key_event| {
                        switch (key_event.code) {
                            .char => |c| {
                                for (keymap, 0..keymap.len) |mapped, i| {
                                    if (c == mapped) {
                                        cpu_instance.registers[reg] = @intCast(i);
                                        cpu_instance.halt = .Running;
                                    }
                                }
                            },
                            .esc => {
                                should_exit = true;
                            },
                            else => {},
                        }
                    },
                    else => {},
                }
            },
        }

        const event = try mibu.events.nextWithTimeout(stdin_file, 10);
        switch (event) {
            .key => |key_event| {
                switch (key_event.code) {
                    .char => |c| {
                        for (keymap, 0..keymap.len) |mapped, i| {
                            if (c == mapped) {
                                cpu_instance.key_state[i] = true;
                            } else {
                                cpu_instance.key_state[i] = false;
                            }
                        }
                    },
                    .esc => {
                        should_exit = true;
                    },
                    else => {},
                }
            },
            else => {},
        }

        if (config.sound and cpu_instance.sound_timer > 0) {
            try writer.writeAll("\x07");
            try writer.writeAll("Ring!");
            try writer.flush();
        }

        for (0..32) |y| {
            for (0..64) |x| {
                const byte_idx = y * 8 + x / 8;
                const bit_idx = @as(u3, @intCast(7 - (x % 8)));
                const pixel = (memory.framebuffer.memory[byte_idx] >> bit_idx) & 0x01;
                try mibu.cursor.goTo(writer, x, y);
                if (pixel == 1) {
                    try mibu.color.bg256(writer, .blue);
                    try writer.writeAll(" ");
                } else {
                    try mibu.color.bg256(writer, .black);
                    try writer.writeAll(" ");
                }
            }
        }
        try writer.flush();

        const elapsed = timer.lap();
        const frame_time = 1_000_000_000 / config.frame_rate;
        if (elapsed < frame_time) {
            std.Thread.sleep(frame_time - elapsed);
        }
    }
    try rt.disableRawMode();
}
