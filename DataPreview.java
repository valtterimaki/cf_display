import java.io.File;

/**
 * Watches data/cf_preview.png, the design preview sent by scripts/preview.sh.
 * When the file changes, it bumps the store's preview count; CoreTriggers then
 * shows the preview screen. A file left over from earlier doesn't show at startup.
 */
public class DataPreview extends DataSource {

  private final DataStore store;
  private final File file;
  private long lastModified = -1;   // -1 = not looked yet

  public DataPreview(DataStore store, File file) {
    super("preview", 1);
    this.store = store;
    this.file = file;
  }

  protected void fetch() {
    long modified = file.lastModified();   // 0 when there's no file
    boolean firstLook = lastModified == -1;
    if (modified != lastModified && modified != 0 && !firstLook) {
      System.out.println("[data] new preview: " + file.getName());
      store.newPreview();
    }
    lastModified = modified;
  }
}
