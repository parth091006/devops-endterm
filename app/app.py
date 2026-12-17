"""A small task-list web app. All settings come from a config file and env vars."""
import json
import os
import sqlite3
from contextlib import closing

from flask import Flask, jsonify, redirect, render_template, request

with open(os.environ["APP_CONFIG"]) as f:
    config = json.load(f)

DB_PATH = os.environ["APP_DB"]
app = Flask(__name__)


def query(sql, args=()):
    with closing(sqlite3.connect(DB_PATH, timeout=5)) as con, con:
        return con.execute(sql, args).fetchall()


query("CREATE TABLE IF NOT EXISTS tasks (id INTEGER PRIMARY KEY, title TEXT NOT NULL)")


@app.get("/")
def index():
    tasks = query("SELECT id, title FROM tasks ORDER BY id DESC")
    return render_template("index.html", tasks=tasks, **config)


@app.post("/add")
def add():
    title = request.form.get("title", "").strip()[: config["max_title_length"]]
    if title:
        query("INSERT INTO tasks (title) VALUES (?)", (title,))
    return redirect("/")


@app.post("/delete/<int:task_id>")
def delete(task_id):
    query("DELETE FROM tasks WHERE id = ?", (task_id,))
    return redirect("/")


@app.get("/health")
def health():
    try:
        query("SELECT 1")
    except sqlite3.Error:
        return jsonify(status="error"), 503
    return jsonify(status="ok")
