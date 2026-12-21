package dev.minta.testlogin;

import android.app.Activity;
import android.os.Bundle;
import android.text.InputType;
import android.view.View;
import android.view.autofill.AutofillManager;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * Login-Formular für die Emulator-Tests von Minta: Benutzer + Passwort mit
 * Autofill-Hinweisen. „Anmelden“ zeigt die Werte im Klartext an (nur Testdaten!)
 * und meldet Android das Formular als abgeschickt, damit Autofill das Speichern
 * anbietet.
 */
public class MainActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        int pad = (int) (24 * getResources().getDisplayMetrics().density);
        root.setPadding(pad, pad * 2, pad, pad);

        TextView title = new TextView(this);
        title.setText("Test-Login");
        title.setTextSize(24);
        root.addView(title);

        EditText user = new EditText(this);
        user.setHint("E-Mail");
        user.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS);
        user.setAutofillHints(View.AUTOFILL_HINT_USERNAME);
        user.setContentDescription("feld-benutzer");
        root.addView(user);

        EditText password = new EditText(this);
        password.setHint("Kennwort");
        password.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        password.setAutofillHints(View.AUTOFILL_HINT_PASSWORD);
        password.setContentDescription("feld-passwort");
        root.addView(password);

        Button login = new Button(this);
        login.setText("Anmelden");
        root.addView(login);

        TextView result = new TextView(this);
        result.setTextSize(16);
        root.addView(result);

        login.setOnClickListener(v -> {
            result.setText("Angemeldet: " + user.getText() + " | " + password.getText());
            AutofillManager afm = getSystemService(AutofillManager.class);
            if (afm != null) afm.commit();
            user.setVisibility(View.GONE);
            password.setVisibility(View.GONE);
            login.setVisibility(View.GONE);
        });
        setContentView(root);
    }
}
