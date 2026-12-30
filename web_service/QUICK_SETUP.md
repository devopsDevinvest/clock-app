# Quick Setup Guide

## For Nginx Server (with environment file)

1. **Create environment file:**
   ```bash
   sudo nano /flask/env_variables
   ```

2. **Add your configuration:**
   ```
   FLASK_ENV=production
   CLOCKAPP_SECRET_KEY=your-secret-key
   CLOCKAPP_JWT_SECRET_KEY=your-jwt-secret
   CLOCKAPP_DB_HOST=your-mysql-host.com
   CLOCKAPP_DB_PORT=3306
   CLOCKAPP_DB_NAME=your-database
   CLOCKAPP_DB_USER=your-user
   CLOCKAPP_DB_PASS=your-password
   ```

3. **Secure the file:**
   ```bash
   sudo chmod 600 /flask/env_variables
   sudo chown www-data:www-data /flask/env_variables
   ```

4. **Done!** Your app will automatically load these settings.

---

## For Google Cloud Run (with environment variables)

1. **Deploy using the script:**
   ```bash
   chmod +x deploy-cloudrun.sh
   ./deploy-cloudrun.sh
   ```

2. **Or manually set env vars in Cloud Console:**
   - Go to Cloud Run → Your Service → Edit & Deploy New Revision
   - Add environment variables under "Variables & Secrets"

3. **Done!** Cloud Run will inject these as environment variables.

---

## Key Files

- `config.py` - Main configuration (already updated)
- `env_variables.example` - Template for nginx deployment
- `Dockerfile.cloudrun` - Docker configuration for Cloud Run
- `deploy-cloudrun.sh` - Automated deployment script
- `DEPLOYMENT_CONFIG.md` - Full documentation

---

## Testing

**Check if config is working:**
```python
# In your Flask app
import os
print(f"Running in: {os.getenv('FLASK_ENV')}")
```

**Check logs:**
- Nginx: Look for "Loading environment variables from /flask/env_variables"
- Cloud Run: Check Cloud Run logs for successful startup

---

## Need Help?

See `DEPLOYMENT_CONFIG.md` for detailed troubleshooting and configuration options.
