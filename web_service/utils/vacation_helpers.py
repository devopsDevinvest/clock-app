import datetime
from extensions import db, logging
from models import User, WorkTime

def update_remaining_vacation_days(user_id, year):
    """
    Update the remaining vacation days for a user based on the vacation days used in a year.
    
    Args:
        user_id (int): The ID of the user
        year (str or int): The year to calculate vacation days for
    """
    try:
        user = User.query.get(user_id)
        if not user:
            logging.error(f"User with ID {user_id} not found")
            return

        # Reset remaining vacation days to default (25) at the start of the year
        user.remaining_vacation_days = 25

        # Count the number of vacation days used in the specified year from WorkTime table
        vacation_days_used = WorkTime.query.filter_by(
            user_id=user_id,
            company_id=user.company_id,
            type_of_worktime='vacation'
        ).filter(WorkTime.clock_in.like(f'{year}%')).count()

        # Update the remaining vacation days for the user
        user.remaining_vacation_days -= vacation_days_used
        db.session.commit()
        
        logging.info(f"Updated remaining vacation days for user {user_id} to {user.remaining_vacation_days}")
    except Exception as e:
        db.session.rollback()
        logging.error(f"Error updating remaining vacation days: {e}")
