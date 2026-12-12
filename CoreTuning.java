import java.io.File;
import java.io.FileReader;
import java.io.Reader;

import processing.data.JSONObject;

/**
 * Tuning files of the dev panels (data/crt.json, flute.json, condition_lines.json):
 * a shared file in git, plus an optional per-machine file next to it (crt.local.json,
 * git-ignored) whose values win, key by key.
 *
 * config.json "tuningSaveLocal": true (on the Pi) makes S in a panel write only the
 * values that differ from the shared file to the local file, so the shared file stays as
 * git has it and auto-update pulls never conflict. Off (the default, dev machines): S
 * writes the shared file, to commit as before.
 *
 * Reset a machine to the shared values: delete its .local.json file and restart.
 */
public class CoreTuning {

  /** Set once at startup from config.json "tuningSaveLocal". */
  public static boolean saveLocal = false;

  /** crt.json → crt.local.json */
  public static File localFile(File shared) {
    String name = shared.getName().replaceFirst("\\.json$", ".local.json");
    return new File(shared.getParentFile(), name);
  }

  /** The shared file's values with the local file's on top. Empty if neither exists. */
  public static JSONObject load(File shared, String tag) {
    JSONObject values = read(shared, tag);
    JSONObject local = read(localFile(shared), tag);
    for (Object key : local.keys()) values.put((String) key, local.get((String) key));
    return values;
  }

  /** Saves the values where "tuningSaveLocal" says. Returns false on an error. */
  public static boolean save(File shared, JSONObject values, String tag) {
    if (!saveLocal) return write(shared, values, tag);

    // Only what differs from the shared file, so later changes to the other values in
    // git still reach this machine
    JSONObject base = read(shared, null);
    JSONObject diff = new JSONObject();
    for (Object k : values.keys()) {
      String key = (String) k;
      if (!base.hasKey(key) || Math.abs(base.getFloat(key) - values.getFloat(key)) > 1e-6) {
        diff.put(key, values.get(key));
      }
    }
    File local = localFile(shared);
    if (diff.keys().isEmpty()) {
      // Same as the shared file: nothing to keep
      if (local.exists() && local.delete()) System.out.println("[" + tag + "] Same as " + shared.getName() + ", removed " + local.getName());
      return true;
    }
    return write(local, diff, tag);
  }

  /** A file's values, empty if it's missing or broken (a broken one is reported).
   *  tag null = don't log the load. */
  static JSONObject read(File file, String tag) {
    if (!file.exists()) return new JSONObject();
    try (Reader reader = new FileReader(file)) {
      JSONObject json = new JSONObject(reader);
      if (tag != null) System.out.println("[" + tag + "] Loaded " + file.getPath());
      return json;
    } catch (Exception e) {
      System.out.println("[" + (tag != null ? tag : "tuning") + "] ERROR reading " + file.getPath() + ": " + e.getMessage());
      return new JSONObject();
    }
  }

  static boolean write(File file, JSONObject json, String tag) {
    boolean ok = json.save(file, "indent=2");
    System.out.println("[" + tag + "] " + (ok ? "Saved " : "ERROR saving ") + file.getPath());
    return ok;
  }
}
