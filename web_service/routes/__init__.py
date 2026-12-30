from flask import Blueprint

# Create blueprint instances
auth_bp = Blueprint('auth', __name__)
company_bp = Blueprint('company', __name__)
users_bp = Blueprint('users', __name__)
work_times_bp = Blueprint('work_times', __name__)
work_schedules_bp = Blueprint('work_schedules', __name__)
holidays_bp = Blueprint('holidays', __name__)

# Import routes
from . import auth, company, users, work_times, work_schedules, holidays