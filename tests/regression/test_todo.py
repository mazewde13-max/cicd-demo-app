import pytest
from playwright.sync_api import expect


def create_task(page, task_data, base_url):
    page.goto("/create_task")
    page.get_by_label("Title:", exact=True).fill(task_data["title"])
    page.get_by_label("Description:", exact=True).fill(task_data["description"])
    page.get_by_role("button", name="Add Task", exact=True).click()
    expect(page).to_have_url(f"{base_url.rstrip('/')}/view_tasks")
    return page.get_by_role("listitem").filter(
        has=page.get_by_role("heading", name=task_data["title"], exact=True)
    )


def test_home_page_links_to_task_list_and_create_form(page, base_url):
    page.goto("/")
    expect(page.get_by_role("heading", name="To-Do App", exact=True)).to_be_visible()

    page.get_by_role("link", name="View Tasks", exact=True).click()
    expect(page).to_have_url(f"{base_url.rstrip('/')}/view_tasks")
    expect(page.get_by_role("heading", name="To-Do List", exact=True)).to_be_visible()

    page.get_by_role("link", name="Back to Home", exact=True).click()
    page.get_by_role("link", name="Create Task", exact=True).click()
    expect(page).to_have_url(f"{base_url.rstrip('/')}/create_task")
    expect(page.get_by_role("button", name="Add Task", exact=True)).to_be_visible()


def test_create_task_survives_reload(page, task_data, base_url):
    task = create_task(page, task_data, base_url)
    expect(task).to_contain_text(task_data["description"])
    expect(task.get_by_role("combobox")).to_have_value("todo")
    page.reload()
    expect(task).to_be_visible()
    expect(task).to_contain_text(task_data["description"])
    expect(task.get_by_role("combobox")).to_have_value("todo")


@pytest.mark.parametrize("status", ["in progress", "completed"])
def test_change_status_survives_reload(page, task_data, status, base_url):
    task = create_task(page, task_data, base_url)
    # Changing status submits a form and navigates back to the task list.
    with page.expect_navigation(wait_until="domcontentloaded"):
        task.get_by_role("combobox").select_option(status)
    page.reload()
    expect(task.get_by_role("combobox")).to_have_value(status)


def test_delete_task_stays_deleted(page, task_data, base_url):
    task = create_task(page, task_data, base_url)
    task.get_by_role("link", name="Delete", exact=True).click()
    expect(task).to_have_count(0)
    page.reload()
    expect(task).to_have_count(0)
