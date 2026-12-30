# Flutter Web Subdirectory Deployment Guide

## Building for Subdirectory

When your Flutter web app is hosted at a subdirectory (like `/clockapp/`), you need to build it with the correct base href:

### Correct Command
```bash
flutter build web --base-href "/clockapp/"
```

### Common Mistakes
❌ `flutter build web --base-href/clockapp/` - Missing space  
❌ `flutter build web --base-href /clockapp` - Missing trailing slash  
❌ `flutter build web --base-href clockapp/` - Missing leading slash  
✅ `flutter build web --base-href "/clockapp/"` - Correct!

---

## Nginx Configuration

Your nginx configuration is crucial. Here's what you need:

```nginx
location /clockapp/ {
    alias /var/www/your-site/build/web/;
    index index.html;
    
    # This is critical - handles Flutter routing
    try_files $uri $uri/ /clockapp/index.html;
}
```

### Key Points:
1. Use `alias` NOT `root` for subdirectories
2. Include trailing slashes in both `location /clockapp/` and the try_files path
3. The try_files directive ensures all routes go to index.html

### After Configuration:
```bash
# Test nginx config
sudo nginx -t

# Reload nginx
sudo systemctl reload nginx

# Or restart if needed
sudo systemctl restart nginx
```

---

## Deployment Steps

1. **Build the Flutter app:**
   ```bash
   flutter build web --base-href "/clockapp/"
   ```

2. **Copy files to server:**
   ```bash
   # Copy the entire build/web directory contents
   scp -r build/web/* user@server:/var/www/your-site/clockapp/
   ```

3. **Set correct permissions:**
   ```bash
   sudo chown -R www-data:www-data /var/www/your-site/clockapp/
   sudo chmod -R 755 /var/www/your-site/clockapp/
   ```

4. **Update nginx configuration** (see example above)

5. **Test and reload nginx:**
   ```bash
   sudo nginx -t
   sudo systemctl reload nginx
   ```

---

## Troubleshooting White Screen

If you see a white screen, check these:

### 1. Browser Console Errors
Open browser DevTools (F12) and check Console tab for errors like:
- `Failed to load resource: 404` - Wrong paths
- `CORS error` - CORS headers needed
- JavaScript errors - Build or routing issues

### 2. Network Tab
Check if resources are loading:
- `/clockapp/main.dart.js` should return 200
- `/clockapp/flutter.js` should return 200
- If 404, your nginx config is wrong

### 3. Check Nginx Logs
```bash
sudo tail -f /var/log/nginx/error.log
sudo tail -f /var/log/nginx/access.log
```

### 4. Verify Base Href in Built Files
```bash
# Check if base href was applied
grep -r "base href" build/web/index.html
# Should show: <base href="/clockapp/">
```

### 5. Common Issues

**Issue: Assets not loading (404s)**
- Solution: Ensure base-href has leading and trailing slashes
- Rebuild with: `flutter build web --base-href "/clockapp/"`

**Issue: Routing doesn't work (404 on refresh)**
- Solution: Add try_files to nginx config
- `try_files $uri $uri/ /clockapp/index.html;`

**Issue: Still seeing white screen**
- Check browser console for specific errors
- Verify nginx is serving from correct directory
- Check file permissions (should be readable by www-data)
- Clear browser cache and hard refresh (Ctrl+F5)

**Issue: Works on / but not on /clockapp/**
- You forgot to rebuild with --base-href
- Or base-href in index.html is wrong

---

## Complete Nginx Example

```nginx
server {
    listen 80;
    server_name your-domain.com;
    
    # Root site (if you have one)
    location / {
        root /var/www/main-site;
        index index.html;
    }
    
    # Flutter app at /clockapp/
    location /clockapp/ {
        alias /var/www/flutter-app/build/web/;
        index index.html;
        
        # Enable CORS if needed
        add_header Access-Control-Allow-Origin * always;
        
        # Cache static assets
        location ~* \.(js|css|png|jpg|jpeg|gif|ico|svg|woff|woff2|ttf|eot)$ {
            expires 1y;
            add_header Cache-Control "public, immutable";
        }
        
        # Handle Flutter routing
        try_files $uri $uri/ /clockapp/index.html;
    }
    
    # Flask API (if you have one)
    location /api/ {
        proxy_pass http://127.0.0.1:5000;
        proxy_set_header Host $host;
        # Used by the API's login rate limit
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

---

## Quick Checklist

Before deploying:
- [ ] Built with `flutter build web --base-href "/clockapp/"`
- [ ] Copied build/web contents to server
- [ ] Updated nginx config with correct `alias` path
- [ ] Added `try_files` directive for routing
- [ ] Tested nginx config with `nginx -t`
- [ ] Reloaded nginx
- [ ] Checked browser console for errors
- [ ] Verified files are accessible (correct permissions)

---

## Testing Locally

You can test the subdirectory setup locally:

```bash
# Build with base-href
flutter build web --base-href "/clockapp/"

# Serve with Python (for testing)
cd build
python -m http.server 8000

# Visit: http://localhost:8000/clockapp/
# (Won't work perfectly but helps verify paths)
```

For proper local testing, set up nginx locally with the same config.

---

## Need More Help?

1. Check nginx error logs
2. Check browser console (F12)
3. Verify index.html has correct base href
4. Test with a simple HTML file first to verify nginx config
5. Compare working vs non-working configurations
