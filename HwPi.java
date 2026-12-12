import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;

/**
 * Real device hardware on the Pi.
 *
 * No GPIO library: the kernel does the GPIO work. Overlays in /boot/firmware/config.txt
 * (see docs/pi.md "Encoder") turn the encoder into a Linux input device:
 *   rotary-encoder overlay → REL_DIAL events, +1 / -1 per detent
 *   gpio-key overlay       → KEY_F24 when the knob is pressed
 * One background thread per /dev/input/event* file reads those events.
 * REL_DIAL and KEY_F24 are used because no mouse or keyboard sends them.
 *
 * Extends HwSimulated, so the keyboard and mouse wheel keep working on the Pi (for
 * problem solving), with or without the knob connected. Presence, light level and LEDs
 * are still the simulated ones: the timer button, LEDs and light sensor aren't wired yet.
 */
public class HwPi extends HwSimulated {

  // From linux/input-event-codes.h
  private static final int EV_KEY = 1;
  private static final int EV_REL = 2;
  private static final int REL_DIAL = 7;
  private static final int KEY_F24 = 194;   // the knob button: no keyboard has it, so the keys and the knob never double up

  // struct input_event on 64-bit Linux: time (16 bytes), type u16, code u16, value s32
  private static final int EVENT_SIZE = 24;

  public HwPi() {
    File[] devices = new File("/dev/input").listFiles((dir, name) -> name.startsWith("event"));
    if (devices == null || devices.length == 0) {
      System.out.println("[hw] WARNING: no /dev/input/event* devices: is the encoder overlay in config.txt?");
      return;
    }
    for (File device : devices) {
      Thread reader = new Thread(() -> readEvents(device), "hw-" + device.getName());
      reader.setDaemon(true);
      reader.start();
    }
  }

  /** Background thread: turns one input device's events into actions. */
  private void readEvents(File device) {
    try (InputStream in = new FileInputStream(device)) {
      System.out.println("[hw] reading " + device);
      byte[] bytes = new byte[EVENT_SIZE];
      ByteBuffer event = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN);
      while (in.readNBytes(bytes, 0, EVENT_SIZE) == EVENT_SIZE) {
        int type = event.getShort(16);
        int code = event.getShort(18);
        int value = event.getInt(20);
        if (type == EV_REL && code == REL_DIAL) {
          push(new HwAction(HwAction.Type.ENCODER_TURN, value));
        } else if (type == EV_KEY && code == KEY_F24 && value == 1) {   // 1 = down, 0 = up, 2 = repeat
          push(new HwAction(HwAction.Type.ENCODER_PRESS));
        }
      }
    } catch (Exception e) {
      System.out.println("[hw] can't read " + device + ": " + e.getMessage());
    }
  }

  public String name() {
    return "pi";
  }
}
