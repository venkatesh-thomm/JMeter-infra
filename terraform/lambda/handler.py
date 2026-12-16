import json
import os

import boto3


ecs = boto3.client("ecs")


def handler(event, context):
    result = ecs.run_task(
        cluster=os.environ["ECS_CLUSTER_ARN"],
        taskDefinition=os.environ["ECS_TASK_DEFINITION_ARN"],
        launchType="FARGATE",
        count=1,
        networkConfiguration={
            "awsvpcConfiguration": {
                "subnets": os.environ["ECS_SUBNET_IDS"].split(","),
                "securityGroups": [os.environ["ECS_SECURITY_GROUP_ID"]],
                "assignPublicIp": "DISABLED",
            }
        },
    )

    if result.get("failures"):
        raise RuntimeError(json.dumps({"ecs_failures": result["failures"]}))

    task_arns = [task["taskArn"] for task in result.get("tasks", [])]
    if not task_arns:
        raise RuntimeError("ECS did not return a started task")

    response = {"taskArns": task_arns}
    print(json.dumps({"request": event, "result": response}))
    return response
