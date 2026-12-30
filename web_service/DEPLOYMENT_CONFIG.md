# Deployment Configuration Guide

This guide explains how to configure the Clock App for different deployment scenarios.

## Configuration Methods

The application supports two methods of providing configuration:

1. **Environment Variables File** (recommended for nginx/traditional servers)
2. **System Environment Variables** (recommended for cloud platforms like Google Cloud Run)

The app will automatically detect and use the appropriate method.

---

## Method 1: Nginx with Environment File

### Setup Steps

1. **Create the environment file** on your server:
   ```bash
   sudo mkdir -p /flask
   sudo nano /flask/env_variables
   ```

2. **Add your configuration** (see `env_variables.example` for template):
   ```bash
   FLASK_ENV=production
   CLOCKAPP_SECRET_KEY=your-secret-key
   CLOCKAPP_JWT_SECRET_KEY=your-jwt-secret
   CLOCKAPP_DB_HOST=your-mysql-host.com
   CLOCKAPP_DB_PORT=3306
   CLOCKAPP_DB_NAME=your-database
   CLOCKAPP_DB_USER=your-user
   CLOCKAPP_DB_PASS=your-password
   ```

3. **Secure the file**:
   ```bash
   sudo chmod 600 /flask/env_variables
   sudo chown www-data:www-data /flask/env_variables
   ```

4. **Nginx configuration** (example):
   ```nginx
   server {
       listen 80;
       server_name your-domain.com;

       location / {
           proxy_pass http://127.0.0.1:5000;
           proxy_set_header Host $host;
           proxy_set_header X-Real-IP $remote_addr;
           proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
           proxy_set_header X-Forwarded-Proto $scheme;
       }
   }
   ```

5. **Start your Flask app** (with gunicorn example):
   ```bash
   cd /path/to/web_service
   gunicorn -w 4 -b 127.0.0.1:5000 app:app
   ```

### Custom File Path

If you want to use a different path for the env file:

```bash
export ENV_FILE_PATH=/custom/path/to/env_file
```

Or add it to your systemd service file:
```ini
[Service]
Environment="ENV_FILE_PATH=/custom/path/to/env_file"
```

---

## Method 2: Google Cloud Run

### Setup Steps

1. **No file needed!** Cloud Run uses environment variables directly.

2. **Set environment variables in Cloud Run**:
   
   Via Cloud Console:
   - Go to Cloud Run → Select your service → Edit & Deploy New Revision
   - Go to "Variables & Secrets" tab
   - Add each variable:
     - `FLASK_ENV` = `production`
     - `CLOCKAPP_SECRET_KEY` = `your-secret-key`
     - `CLOCKAPP_JWT_SECRET_KEY` = `your-jwt-secret`
     - `CLOCKAPP_DB_HOST` = `your-mysql-host.com`
     - `CLOCKAPP_DB_PORT` = `3306`
     - `CLOCKAPP_DB_NAME` = `your-database`
     - `CLOCKAPP_DB_USER` = `your-user`
     - `CLOCKAPP_DB_PASS` = `your-password`

   Via gcloud CLI:
   ```bash
   gcloud run deploy clock-app \
     --set-env-vars="FLASK_ENV=production" \
     --set-env-vars="CLOCKAPP_SECRET_KEY=your-secret" \
     --set-env-vars="CLOCKAPP_JWT_SECRET_KEY=your-jwt-secret" \
     --set-env-vars="CLOCKAPP_DB_HOST=your-mysql-host.com" \
     --set-env-vars="CLOCKAPP_DB_PORT=3306" \
     --set-env-vars="CLOCKAPP_DB_NAME=your-database" \
     --set-env-vars="CLOCKAPP_DB_USER=your-user" \
     --set-env-vars="CLOCKAPP_DB_PASS=your-password"
   ```

3. **Using Secret Manager** (recommended for sensitive data):
   ```bash
   # Create secrets
   echo -n "your-secret-key" | gcloud secrets create clockapp-secret-key --data-file=-
   echo -n "your-jwt-secret" | gcloud secrets create clockapp-jwt-secret --data-file=-
   
   # Deploy with secrets
   gcloud run deploy clock-app \
     --set-secrets="CLOCKAPP_SECRET_KEY=clockapp-secret-key:latest" \
     --set-secrets="CLOCKAPP_JWT_SECRET_KEY=clockapp-jwt-secret:latest"
   ```

---

## How It Works

The `config.py` file:

1. **Checks for environment file** at `/flask/env_variables` (or custom path)
2. **Loads variables from file** if it exists (nginx scenario)
3. **Falls back to system environment variables** if no file (Cloud Run scenario)
4. **Environment variables take precedence** over file values (for overrides)

This means:
- ✅ Works seamlessly with nginx + file-based config
- ✅ Works seamlessly with Google Cloud Run env vars
- ✅ Works in development with local SQLite
- ✅ Can override file values with env vars if needed

---

## Security Best Practices

### For Nginx Deployment:
```bash
# Secure the environment file
chmod 600 /flask/env_variables
chown www-data:www-data /flask/env_variables

# Add to .gitignore
echo "/flask/env_variables" >> .gitignore
```

### For Google Cloud Run:
- ✅ Use Secret Manager for sensitive data
- ✅ Use IAM roles to control access
- ✅ Enable VPC connector for database security
- ✅ Use Cloud SQL Proxy for MySQL connections

### General:
- 🔒 Never commit secrets to version control
- 🔒 Use strong, unique keys for production
- 🔒 Rotate secrets regularly
- 🔒 Use different credentials for different environments

---

## Testing Your Configuration

### Check if env file is loaded:
```bash
# Check your Flask app logs when it starts
# You should see: "Loading environment variables from /flask/env_variables"
# Or: "No env file found at /flask/env_variables, using environment variables directly"
```

### Verify environment variables are set:
```python
# Add to your app temporarily
import os
print(f"FLASK_ENV: {os.getenv('FLASK_ENV')}")
print(f"Using database: {config.SQLALCHEMY_DATABASE_URI}")
```

---

## Troubleshooting

### Issue: "Required environment variable 'X' is not set"
**Solution**: Ensure the variable is either in `/flask/env_variables` or set as an environment variable.

### Issue: File not found error
**Solution**: The file path doesn't exist. Either create `/flask/env_variables` or set `ENV_FILE_PATH` to the correct location.

### Issue: Permission denied
**Solution**: Check file permissions:
```bash
sudo chmod 600 /flask/env_variables
sudo chown www-data:www-data /flask/env_variables
```

### Issue: Database connection fails
**Solution**: 
- Verify MySQL client libraries are installed
- Check database credentials
- Ensure database server allows connections from your app
- For Cloud Run, configure VPC connector or Cloud SQL Proxy

---

## Migration from Old Config

If you're migrating from the old config:

1. **Backup your current configuration**
2. **Create environment file or set env vars**
3. **Test in development first**
4. **Deploy to production**
5. **Monitor logs for any issues**

The new config is backwards compatible and will work with existing deployments.
