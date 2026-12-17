# Maaş Asistanı · Google Play

Package com.kirtagapps.maassayaci2. The release scaffold follows the existing Build Android AAB job. Only files in the temporary runner checkout are generated. The workflow installs platform/MainActivity.kt for local encrypted file export and payment reminders. Use play-wif.yml for release builds.

Run Salary Play via WIF from main. The default check mode requests a short-lived Android Publisher token, lists tracks and bundles using an edit, then discards the edit. It never uploads a file. Do not start while another Play edit is in progress.

The internal option requires an explicit dispatch. It derives the next code from visible bundles and tracks with a floor of 12, retains the name from pubspec.yaml, uses the existing upload key and releases only to internal testing. The Play client rejects stale or mismatched codes. Play may review the internal submission automatically. Validate discards the production edit. Production requires explicit dispatch and rejects conflicting reviews. The one-time promote.yml job for 1.4.0 checks a successful validation run and unchanged sources before submitting the exact artifact and audited AdMob declaration. A shared publisher may have permissions on other apps, so restrict main branch writes and review workflow changes.

For the GitHub provider with google.subject mapped to assertion.sub, an administrator can authorize this exact main subject once in Cloud Shell.

```sh
gcloud iam service-accounts add-iam-policy-binding kirtag-play-publisher@kirtag-apps.iam.gserviceaccount.com --project=kirtag-apps --role=roles/iam.workloadIdentityUser --member='principal://iam.googleapis.com/projects/886880840300/locations/global/workloadIdentityPools/github-pool/subject/repo:ozgurkirtag/maas_sayaci:ref:refs/heads/main'
```
