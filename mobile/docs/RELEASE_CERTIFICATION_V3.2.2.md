# Certificación de Liberación — DulceGestión Mobile V3.2.2+11

| Evaluación | Dictamen | Justificación |
| :--- | :--- | :--- |
| **Instalación QA (`staging`)** | **GO** | Flavor `staging` (`com.dulcegestion.mobile.staging`, `DulceGestión QA`) aislado, compilado y verificado. |
| **Iniciar homologación Sandbox** | **GO** | Capacidades dinámicas, SDK Core Methods `1.0.4`, `FinancialRecoveryJournal` y endpoints de recuperación V3.6.2 implementados y probados. |
| **Compatibilidad de Production con Checkout Pro** | **GO** | Flavor `production` (`com.dulcegestion.mobile`) conserva Google OAuth, Checkout Pro y cero regresiones. |
| **Habilitar pagos nativos reales en Production** | **NO-GO** | Pendiente de completar homologación real Sandbox (Escenarios A–G), verificación de webhooks y autorización expresa. |
