from flask import Flask
from flask import send_from_directory, jsonify
from flask_cors import CORS
from werkzeug.middleware.proxy_fix import ProxyFix
from extensions import db, bcrypt, login_manager
import os
import click
from config import config
from models import User, Company
from utils.auth_helpers import hash_password
from utils.cleanup_login_attempts import cleanup_login_attempts
import logging

# Import blueprints
from routes import auth_bp, company_bp, users_bp, work_times_bp, work_schedules_bp, holidays_bp

logging.basicConfig(
    level=logging.INFO,  # or logging.DEBUG for more detail
    format='%(asctime)s %(levelname)s %(name)s %(message)s'
)

def create_app(config_overrides=None):
    app = Flask(__name__)
    
    # Apply configuration
    app.config.from_object(config)
    if config_overrides:
        app.config.update(config_overrides)
    
    # Apply ProxyFix middleware to handle X-Forwarded-For headers correctly
    # This is needed when running behind nginx or other reverse proxies
    app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1, x_host=1, x_prefix=1)
    
    # Initialize extensions
    db.init_app(app)
    bcrypt.init_app(app)
    login_manager.init_app(app)
    CORS(app)
    
    # Register blueprints
    app.register_blueprint(auth_bp, url_prefix='/api')
    app.register_blueprint(company_bp, url_prefix='/api/companies')
    app.register_blueprint(users_bp, url_prefix='/api/users')
    app.register_blueprint(work_times_bp, url_prefix='/api/work_times')
    app.register_blueprint(work_schedules_bp, url_prefix='/api/work_schedules')
    app.register_blueprint(holidays_bp, url_prefix='/api/years')
    
    # Basic health check route
    @app.route('/health')
    def health_check():
        return {"status": "healthy"}, 200
    
    @login_manager.user_loader
    def load_user(user_id):
        return User.query.get(int(user_id))
    
        
    @app.route('/logos/<path:filename>')
    def serve_logo(filename):
        return send_from_directory(os.path.join(app.root_path, 'logos'), filename)
    
    # Add custom error handlers
    @app.errorhandler(404)
    def not_found(error):
        return jsonify({"error": "Not found"}), 404

    @app.errorhandler(500)
    def internal_error(error):
        return jsonify({"error": "Internal server error"}), 500

    register_commands(app)

    # Initialize database
    with app.app_context():
        db.create_all()
    
    return app

def register_commands(app):
    @app.cli.command('create-superadmin')
    @click.option('--email', prompt=True)
    @click.option('--password', prompt=True, hide_input=True, confirmation_prompt=True)
    def create_superadmin(email, password):
        """Create a superadmin account. This is the only way to get the first one."""
        if User.query.filter_by(email=email).first():
            raise click.ClickException('Email already exists')

        # Every user belongs to a company, so superadmins share an internal one
        company = Company.query.filter_by(name='System').first()
        if not company:
            company = Company(id=Company.generate_id(), name='System')
            company.convert_to_paid()
            db.session.add(company)

        db.session.add(User(first_name='Super', last_name=email, email=email,
                            password=hash_password(password), company_id=company.id,
                            role='superadmin'))
        db.session.commit()
        click.echo(f'Created superadmin {email}')

    @app.cli.command('cleanup-login-attempts')
    def cleanup_command():
        """Delete login attempts older than one day."""
        click.echo(f'Deleted {cleanup_login_attempts()} old login attempts')

if __name__ == '__main__':
    app = create_app()
    # Check if we're in development mode
    if os.environ.get('FLASK_ENV') == 'production':
        # Use Waitress for production
        try:
            from waitress import serve
            logging.info("Starting production server with Waitress on port 5002")
            serve(app, host='127.0.0.1', port=5002)
        except ImportError:
            logging.error("Waitress not installed. Install with: pip install waitress")
            logging.info("Falling back to Flask development server")
            app.run(host='127.0.0.1', port=5002, debug=False)
    else:
        # Use Flask's built-in development server
        logging.info("Starting development server with Flask on port 5002")
        app.run(host='127.0.0.1', port=5002, debug=True)
