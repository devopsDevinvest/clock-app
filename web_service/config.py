import os
import urllib.parse
from pathlib import Path

def load_env_file(filepath='/flask/env_variables'):
    """
    Load environment variables from a file if it exists.
    This is useful for nginx deployments where env vars are stored in a file.
    Google Cloud Run will use environment variables directly, so this won't affect it.
    
    File format should be:
    VARIABLE_NAME=value
    ANOTHER_VAR=another_value
    """
    env_file = Path(filepath)
    if env_file.exists():
        print(f"Loading environment variables from {filepath}")
        with open(env_file, 'r') as f:
            for line in f:
                line = line.strip()
                # Skip empty lines and comments
                if line and not line.startswith('#'):
                    # Split on first = only
                    if '=' in line:
                        key, value = line.split('=', 1)
                        # Only set if not already in environment (env vars take precedence)
                        if key.strip() not in os.environ:
                            os.environ[key.strip()] = value.strip()
    else:
        print(f"No env file found at {filepath}, using environment variables directly")

# Try to load from file first (for nginx), but don't fail if file doesn't exist
# This allows the app to work both with file-based config (nginx) and env vars (Cloud Run)
# You can override the default path by setting ENV_FILE_PATH environment variable
try:
    env_file_path = os.environ.get('ENV_FILE_PATH', '/flask/env_variables')
    load_env_file(env_file_path)
except Exception as e:
    print(f"Note: Could not load env file: {e}. Using environment variables directly.")

def get_env_var(name, default=None):
    value = os.environ.get(name, default)
    if value is None and default is None:
        raise RuntimeError(f"Required environment variable '{name}' is not set.")
    return value

class Config:
    # SQLAlchemy configs
    SQLALCHEMY_TRACK_MODIFICATIONS = False
    SQLALCHEMY_POOL_RECYCLE = 280
    SQLALCHEMY_POOL_TIMEOUT = 30
    SQLALCHEMY_POOL_SIZE = 30
    SQLALCHEMY_MAX_OVERFLOW = 10

class DevelopmentConfig(Config):
    DEBUG = True
    # Use SQLite for local development
    SQLALCHEMY_DATABASE_URI = 'sqlite:///clock_app_dev.db'
    # Development only. Production has no fallback and refuses to start without real keys.
    SECRET_KEY = os.environ.get('CLOCKAPP_SECRET_KEY', 'dev-secret-key-change-in-production')
    JWT_SECRET_KEY = os.environ.get('CLOCKAPP_JWT_SECRET_KEY', 'dev-jwt-secret-change-in-production')

class ProductionConfig(Config):
    DEBUG = False

    def __init__(self):
        self.SECRET_KEY = get_env_var('CLOCKAPP_SECRET_KEY')
        self.JWT_SECRET_KEY = get_env_var('CLOCKAPP_JWT_SECRET_KEY')

    # Use MySQL for production
    @property 
    def SQLALCHEMY_DATABASE_URI(self):
        DB_HOST = get_env_var('CLOCKAPP_DB_HOST')
        DB_PORT = os.environ.get('CLOCKAPP_DB_PORT', '3306')
        DB_NAME = get_env_var('CLOCKAPP_DB_NAME')
        DB_USER = get_env_var('CLOCKAPP_DB_USER')
        DB_PASS = get_env_var('CLOCKAPP_DB_PASS')
        # MySQL connection string
        return f'mysql+pymysql://{DB_USER}:{DB_PASS}@{DB_HOST}:{DB_PORT}/{DB_NAME}?charset=utf8mb4'

# Select config based on environment
config = ProductionConfig() if os.environ.get('FLASK_ENV') == 'production' else DevelopmentConfig()
