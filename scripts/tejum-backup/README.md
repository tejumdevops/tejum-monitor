# Tejum backup runner
Operator-provisioned filesystem backups only. Install the executable in a trusted PATH for a dedicated service account, install Restic independently, initialize an encrypted repository and configure pinned SSH host keys for SFTP. Do not use root or reuse broad SSH credentials. Set TEJUM_BACKUP_HOME consistently for the shell and scheduler. Create private directories policies, secrets and state (0700). Policy JSON example:
```json
{"id":"web","destination_id":"registered-destination-id","paths":["/srv/web"],"hour_utc":2,"daily":true,"repository":"sftp:backup-alias:/repositories/web"}
```
Store the repository password in secrets/web.password (0600). Policy files must also be 0600. Use a separately authorized user systemd timer running tejum-backup tick every 15 minutes; persistent unattended execution requires user lingering or an administrator-managed service. Verify exact policy match in app before requesting a backup. No automatic pruning; database/VM consistency is not guaranteed. A metadata check is not a full recovery test. Never point a test policy at production data.
