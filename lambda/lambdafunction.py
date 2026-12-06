
import json
import os
import uuid
import boto3
import base64

from datetime import datetime, timezone
from boto3.dynamodb.conditions import Attr


# ========================================
# DYNAMODB CONFIGURATION
# ========================================

dynamodb = boto3.resource("dynamodb")

TABLE_NAME = os.environ.get("TABLE_NAME", "employee-table")

table = dynamodb.Table(TABLE_NAME)


# ========================================
# CORS CONFIGURATION
# ========================================

ALLOWED_ORIGIN = os.environ.get("ALLOWED_ORIGIN", "")


def get_headers():

    return {
        "Content-Type": "application/json",
        "Access-Control-Allow-Origin": ALLOWED_ORIGIN,
        "Access-Control-Allow-Headers": "Content-Type",
        "Access-Control-Allow-Methods": "GET,POST,OPTIONS"
    }


# ========================================
# RESPONSE FUNCTION
# ========================================

def response(status_code, body):

    return {
        "statusCode": status_code,
        "headers": get_headers(),
        "body": json.dumps(
            body,
            default=str
        )
    }


# ========================================
# MAIN LAMBDA HANDLER
# ========================================

def lambda_handler(event, context):

    print("Received event:", json.dumps(event))

    try:

        http_method = event.get(
            "httpMethod",
            ""
        ).upper()


        # ====================================
        # OPTIONS REQUEST
        # ====================================

        if http_method == "OPTIONS":

            return {
                "statusCode": 200,
                "headers": get_headers(),
                "body": ""
            }


        # ====================================
        # GET EMPLOYEES
        # ====================================

        if http_method == "GET":

            employees = []

            scan_kwargs = {}

            while True:

                result = table.scan(
                    **scan_kwargs
                )

                employees.extend(
                    result.get("Items", [])
                )

                last_key = result.get(
                    "LastEvaluatedKey"
                )

                if not last_key:
                    break

                scan_kwargs["ExclusiveStartKey"] = last_key


            return response(
                200,
                employees
            )


        # ====================================
        # POST EMPLOYEE
        # ====================================

        elif http_method == "POST":

            body = event.get("body")

            if not body:

                return response(
                    400,
                    {
                        "message": "Request body is required"
                    }
                )


            if event.get("isBase64Encoded"):

                body = base64.b64decode(
                    body
                ).decode("utf-8")


            employee_data = json.loads(body)

            if not isinstance(employee_data, dict):
                return response(
                    400,
                    {
                        "message": "Request body must be a JSON object"
                    }
                )


            # Validate input

            name = employee_data.get("name", "")
            email = employee_data.get("email", "")
            department = employee_data.get("department", "")


            if not all(
                isinstance(value, str) and value.strip()
                for value in (name, email, department)
            ):

                return response(
                    400,
                    {
                        "message": "Name, email and department are required"
                    }
                )


            # Generate employee ID

            employee_id = str(uuid.uuid4())


            employee = {

                "id": employee_id,

                "name": name.strip(),

                "email": email.strip(),

                "department": department.strip(),

                "createdAt": datetime.now(
                    timezone.utc
                ).isoformat()

            }


            # Insert into DynamoDB

            table.put_item(
                Item=employee,
                ConditionExpression=Attr("id").not_exists()
            )


            return response(
                201,
                {
                    "message": "Employee added successfully",
                    "employee": employee
                }
            )


        # ====================================
        # UNSUPPORTED METHOD
        # ====================================

        else:

            return response(
                405,
                {
                    "message": "Method not allowed"
                }
            )


    except json.JSONDecodeError:

        return response(
            400,
            {
                "message": "Invalid JSON request body"
            }
        )


    except Exception as error:

        print(
            "ERROR:",
            str(error)
        )

        return response(
            500,
            {
                "message": "Internal server error"
            }
        )
