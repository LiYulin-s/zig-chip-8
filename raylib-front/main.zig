const std = @import("std");
const zig_chip_8 = @import("zig_chip_8");
const rl = @import("raylib");
const rl_gui = @import("raygui");

const keymap = [_]rl.KeyboardKey{
    .x,
    .one,
    .two,
    .three,
    .q,
    .w,
    .e,
    .a,
    .s,
    .d,
    .z,
    .c,
    .four,
    .r,
    .f,
    .v,
};

const BuzzerConfig = struct {
    frequency: f32,
    duty: f32,
    amplitude: f32,

    sample_rate: f32,
    audio_buffer_frames: usize,
};

const Buzzer = struct {
    phase: f32 = 0.0,

    config: BuzzerConfig,

    pub fn new(config: BuzzerConfig) Buzzer {
        return Buzzer{
            .phase = 0.0,
            .config = config,
        };
    }

    fn generate(self: *Buzzer, samples: []i16, active: bool) void {
        if (!active) {
            for (samples) |*sample| {
                sample.* = 0;
            }
            self.phase = 0.0;
            return;
        }

        const increment = self.config.frequency / self.config.sample_rate;

        for (samples) |*sample| {
            const sample_value: f32 = if (self.phase < self.config.duty)
                self.config.amplitude
            else
                -self.config.amplitude;

            sample.* = @intFromFloat(sample_value);

            self.phase += increment;
            if (self.phase >= 1.0) {
                self.phase -= 1.0;
            }
        }
    }
};

fn handleKeypad(cpu: *zig_chip_8.Cpu) void {
    for (keymap, 0..keymap.len) |mapped, i| {
        if (rl.isKeyDown(mapped)) {
            cpu.key_state[i] = true;
        } else {
            cpu.key_state[i] = false;
        }
    }
}

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const allocator = gpa.allocator();
    var mem = zig_chip_8.Mapper.new(allocator);
    var cpu_instance = zig_chip_8.Cpu.new(&mem);
    defer mem.deinit(allocator);
    try mem.program.load(zig_chip_8.rom.pong);

    rl.initWindow(640, 480, "Zig Chip-8 Emulator");
    defer rl.closeWindow();
    const frame_rate = 120;

    rl.setTargetFPS(frame_rate);

    rl.initAudioDevice();
    defer rl.closeAudioDevice();

    rl.setAudioStreamBufferSizeDefault(4096);

    const audio_stream = try rl.loadAudioStream(44100, 16, 1);
    defer rl.unloadAudioStream(audio_stream);

    rl.playAudioStream(audio_stream);

    var buzzer = Buzzer.new(.{
        .frequency = 440.0,
        .amplitude = 20000.0,
        .duty = 0.5,
        .sample_rate = 44100.0,
        .audio_buffer_frames = 4096,
    });
    var audio_samples = [_]i16{0} ** 4096;
    buzzer.generate(audio_samples[0..], false);
    rl.updateAudioStream(audio_stream, audio_samples[0..].ptr, @intCast(buzzer.config.audio_buffer_frames));

    var instruction_count: u32 = 0;
    var pause: bool = false;

    while (!rl.windowShouldClose()) {
        rl.beginDrawing();
        defer rl.endDrawing();
        rl.clearBackground(rl.Color.dark_gray);

        if (rl_gui.button(.{ .height = 30, .width = 60, .x = 580, .y = 450 }, "LOAD ROM")) {}

        if (rl.isKeyPressed(.enter)) {
            pause = !pause;
        }

        if (rl.isKeyPressed(.p)) {
            cpu_instance.reset();
            mem.stack.clear();
            instruction_count = 0;
            pause = false;
        }

        switch (cpu_instance.halt) {
            .Running => if (!pause) for (0..600 / frame_rate) |_| {
                cpu_instance.step() catch |err| {
                    std.debug.print("Error during execution: {any}\n", .{err});
                    break;
                };
                instruction_count += 1;
                cpu_instance.updateTimers();
            },
            .WaitingForKey => |register_x| {
                for (keymap, 0..keymap.len) |mapped, i| {
                    if (rl.isKeyPressed(mapped)) {
                        cpu_instance.registers[register_x] = @as(u8, @intCast(i));
                        cpu_instance.halt = .Running;
                        break;
                    }
                }
            },
        }

        handleKeypad(&cpu_instance);

        const buzzer_active = cpu_instance.sound_timer > 0;
        if (rl.isAudioStreamProcessed(audio_stream)) {
            buzzer.generate(audio_samples[0..], buzzer_active);
            rl.updateAudioStream(audio_stream, audio_samples[0..].ptr, @intCast(buzzer.config.audio_buffer_frames));
        }

        // Display framebuffer - 64x32 pixels
        for (0..32) |y| {
            for (0..64) |x| {
                const byte_idx = y * 8 + x / 8;
                const bit_idx = @as(u3, @intCast(7 - (x % 8)));
                const pixel = (mem.framebuffer.memory[byte_idx] >> bit_idx) & 0x01;
                if (pixel == 1) {
                    rl.drawRectangle(@intCast(x * 10), @intCast(y * 10), @intCast(10), @intCast(10), rl.Color.yellow);
                } else {
                    rl.drawRectangle(@intCast(x * 10), @intCast(y * 10), @intCast(10), @intCast(10), rl.Color.dark_brown);
                }
            }
        }

        var status_buf: [200:0]u8 = undefined;
        const status_text = try std.fmt.bufPrintZ(&status_buf, "PC: {x:0>3}, I: {x:0>3}, Count: {}\nOp: {s}\nSpace=Step, Enter=Pause, P=Reset\nV0-V7: {x:0>2} {x:0>2} {x:0>2} {x:0>2} {x:0>2} {x:0>2} {x:0>2} {x:0>2}\nV8-VF: {x:0>2} {x:0>2} {x:0>2} {x:0>2} {x:0>2} {x:0>2} {x:0>2} {x:0>2}", .{
            cpu_instance.program_counter,
            cpu_instance.index_register,
            instruction_count,
            @tagName(cpu_instance.current_operation),
            cpu_instance.registers[0],
            cpu_instance.registers[1],
            cpu_instance.registers[2],
            cpu_instance.registers[3],
            cpu_instance.registers[4],
            cpu_instance.registers[5],
            cpu_instance.registers[6],
            cpu_instance.registers[7],
            cpu_instance.registers[8],
            cpu_instance.registers[9],
            cpu_instance.registers[10],
            cpu_instance.registers[11],
            cpu_instance.registers[12],
            cpu_instance.registers[13],
            cpu_instance.registers[14],
            cpu_instance.registers[15],
        });

        rl.drawText(status_text, 10, 350, 16, rl.Color.white);
    }
}
