package org.hakios.iosboot;

import android.app.Activity;
import android.app.AlertDialog;
import android.graphics.Typeface;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;

/**
 * "Démarrer iOS": one start of HakiOS from the slot Android does not use.
 *
 * The work is the script in assets (hakios-ios.sh), run as root through Magisk's su: "status" reads the slots and says
 * whether a start would go ahead, "boot" marks HakiOS's slot active for one start and restarts. The button is enabled
 * only after a status that says "boot would go ahead", and asks once more before it acts.
 */
public class MainActivity extends Activity {
    private TextView out;
    private Button check, boot;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private File script;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        int pad = (int) (16 * getResources().getDisplayMetrics().density);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(pad, pad * 3, pad, pad);

        TextView title = new TextView(this);
        title.setText("Démarrer iOS (HakiOS)");
        title.setTextSize(24);
        root.addView(title);

        TextView help = new TextView(this);
        help.setText("Démarre iOS une seule fois depuis l'autre slot. Le redémarrage suivant revient à Android. "
                + "Il faut l'accès root (Magisk).");
        help.setPadding(0, pad / 2, 0, pad);
        root.addView(help);

        check = new Button(this);
        check.setText("Vérifier");
        check.setOnClickListener(v -> run("status"));
        root.addView(check);

        boot = new Button(this);
        boot.setText("Redémarrer sous iOS");
        boot.setEnabled(false);
        boot.setOnClickListener(v -> new AlertDialog.Builder(this)
                .setTitle("Redémarrer sous iOS ?")
                .setMessage("Le téléphone redémarre sous iOS pour un seul démarrage. "
                        + "Pour revenir à Android, redémarre iOS (ou garde le bouton marche appuyé).")
                .setPositiveButton("Redémarrer", (d, w) -> run("boot"))
                .setNegativeButton("Annuler", null)
                .show());
        root.addView(boot);

        out = new TextView(this);
        out.setTypeface(Typeface.MONOSPACE);
        out.setTextSize(11);
        out.setTextIsSelectable(true);
        ScrollView scroll = new ScrollView(this);
        scroll.addView(out);
        root.addView(scroll, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1));

        setContentView(root);
        try {
            script = copyScript();
            run("status");
        } catch (Exception e) {
            out.setText("Script introuvable : " + e);
        }
    }

    private File copyScript() throws Exception {
        File f = new File(getFilesDir(), "hakios-ios.sh");
        try (InputStream in = getAssets().open("hakios-ios.sh"); OutputStream o = new FileOutputStream(f)) {
            byte[] buf = new byte[8192];
            for (int n; (n = in.read(buf)) > 0; ) {
                o.write(buf, 0, n);
            }
        }
        return f;
    }

    private void run(String what) {
        check.setEnabled(false);
        boot.setEnabled(false);
        out.setText(what.equals("boot") ? "Redémarrage...\n" : "Vérification...\n");
        new Thread(() -> {
            StringBuilder text = new StringBuilder();
            int code;
            try {
                Process p = new ProcessBuilder("su", "-c", "sh " + script.getAbsolutePath() + " " + what)
                        .redirectErrorStream(true).start();
                try (BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                    for (String line; (line = r.readLine()) != null; ) {
                        text.append(line).append('\n');
                    }
                }
                code = p.waitFor();
            } catch (Exception e) {
                text.append("Pas d'accès root : ").append(e).append('\n');
                code = -1;
            }
            final int exit = code;
            final String shown = text.toString();
            ui.post(() -> {
                out.setText(shown.isEmpty() ? "(rien, code " + exit + " : accès root refusé ?)" : shown);
                check.setEnabled(true);
                boot.setEnabled(what.equals("status") && exit == 0 && shown.contains("boot would go ahead"));
            });
        }).start();
    }
}
