import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.concurrent.ConcurrentLinkedQueue;

/**
 * Real device hardware on the Pi.
 *
 * No GPIO library: the kernel does the GPIO work. Overlays in /boot/firmware/config.txt
 * (see docs/pi.md "Encoder") turn the encoder into a Linux input device:
 *   rotary-encoder overlay → REL_DIAL events, +1 / -1 per detent
 *   gpio-key overlay       → KEY_ENTER when the knob is pressed
 * One background thread per /dev/input/event* file reads those events.
 * REL_DIAL is used because no mouse sends it; Enter from a USB keyboard also counts
 * as a knob press, which is harmless.
 *
 * Not wired yet: the timer button (another gpio-key with its own keycode), LEDs and the
 * light sensor. Until then: always present, full light, LEDs only remembered.
 */
public class HwPi implements HwDevice {

  private static final int LED_COUNT = 3;

  // From linux/input-event-codes.h
  private static final int EV_KEY = 1;
  private static final int EV_REL = 2;
  private static final int REL_DIAL = 7;
  private static final int KEY_ENTER = 28;

  // struct input_event on 64-bit Linux: time (16 bytes), type u16, code u16, value s32
  private static final int EVENT_SIZE = 24;

  private final ConcurrentLinkedQueue<HwAction> actions = new ConcurrentLinkedQueue<>();
  private final float[] leds = new float[LED_COUNT];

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
          actions.add(new HwAction(HwAction.Type.ENCODER_TURN, value));
        } else if (type == EV_KEY && code == KEY_ENTER && value == 1) {   // 1 = down, 0 = up, 2 = repeat
          actions.add(new HwAction(HwAction.Type.ENCODER_PRESS));
        }
      }
    } catch (Exception e) {
      System.out.println("[hw] can't read " + device + ": " + e.getMessage());
    }
  }

  public void update(float now) {
    // Nothing to poll: the reader threads queue actions.
  }

  public HwAction pollAction() {
    return actions.poll();
  }

  public boolean presence() {
    return true;
  }

  public float lightLevel() {
    return 1;
  }

  public int ledCount() {
    return LED_COUNT;
  }

  public void setLed(int index, float brightness) {
    // TODO: drive the real LED.
    if (index >= 0 && index < LED_COUNT) leds[index] = Math.max(0, Math.min(1, brightness));
  }

  public float getLed(int index) {
    return (index >= 0 && index < LED_COUNT) ? leds[index] : 0;
  }

  public String name() {
    return "pi";
  }
}
