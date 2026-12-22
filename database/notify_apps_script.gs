/**
 * Store View — email notifications (free, sends from your Gmail).
 * Professional English HTML mails with tables.
 *
 * SETUP (one time, ~2 minutes):
 * 1. script.google.com -> New project -> paste this whole file.
 * 2. Deploy -> New deployment -> type "Web app".
 *    Execute as: Me | Who has access: Anyone. Deploy, authorize.
 * 3. Copy the Web App URL (https://script.google.com/macros/s/.../exec).
 * 4. Paste it in index.html as NOTIFY_WEBHOOK_URL and push/merge.
 *
 * UPDATE (when this file changes):
 * Deploy -> Manage deployments -> Edit (pencil) -> Version: New version -> Deploy.
 * The Web App URL stays the same, nothing changes on the site.
 *
 * Events from the site:
 *  - submitted           -> TO Circle Head, CC AM + Admin (Admin if no CH yet)
 *  - reviewed            -> TO store user, CC CH / AM / Admin
 *  - retake_resubmitted  -> TO Circle Head, CC AM + Admin
 *  - registration        -> TO Admin(s): new self-registration request
 *  - registration_approved -> TO the new manager: account approved
 */

var NAVY = "#0b2a4a";
var GOLD = "#c9a227";
var TABLE_HEAD = "#33475b"; /* dark slate-navy, as in user's reference table */

function doPost(e) {
  try {
    var d = JSON.parse(e.postData.contents);
    var to = (d.to || []).filter(function (x) { return x; }).join(",");
    var cc = (d.cc || []).filter(function (x) { return x; }).join(",");
    if (!to) return ok({ skipped: "no recipients" });

    var mail = buildMail(d);
    if (!mail) return ok({ skipped: "unknown type" });

    var msg = { to: to, subject: mail.subject, body: mail.text, htmlBody: mail.html };
    if (cc) msg.cc = cc;
    MailApp.sendEmail(msg);
    return ok({ sent: true, to: to, cc: cc });
  } catch (err) {
    return ok({ error: String(err) });
  }
}

function buildMail(d) {
  if (d.type === "submitted" || d.type === "retake_resubmitted") {
    return managerMail(d);
  }
  if (d.type === "reviewed") {
    return reviewedMail(d);
  }
  if (d.type === "registration") {
    return registrationMail(d);
  }
  if (d.type === "registration_approved") {
    return registrationApprovedMail(d);
  }
  return null;
}

/* ---------- Mail 1: to managers ---------- */
function managerMail(d) {
  var isRetake = d.type === "retake_resubmitted";
  var subject = (isRetake
    ? "[Store View] Retake Resubmitted for Approval — "
    : "[Store View] Submission Received for Approval — ") +
    d.store + " (" + d.circle + ") · " + d.month;

  var intro = isRetake
    ? "The store user has re-submitted the retake photos. The submission is pending your review and approval."
    : "A new store arrangement submission has been received and is pending your review and approval.";

  var instruction = "Please review the checklist and photos, approve the correct photos, " +
    "and mark Retake for any incorrect photo with remarks. " +
    "The store user will automatically receive a retake link for the pending sections.";

  var rows = [[
    esc(d.store) + (d.storeCode ? "<br><span style=\"color:#666;font-size:12px\">" + esc(d.storeCode) + "</span>" : ""),
    esc(d.circle), esc(d.month), esc(d.submittedBy || "-"),
    esc(d.submitterEmail || "-"),
    d.approveLink
      ? "<a href=\"" + escAttr(d.approveLink) + "\" style=\"color:" + NAVY + ";font-weight:bold\">Review &amp; Approve</a>"
      : "-"
  ]];

  var html = wrapHtml(
    p("Dear Team,") +
    p(intro) +
    table(["Store", "Circle", "Month", "Submitted By", "Email", "Review Link"], rows) +
    p(instruction) +
    signOff()
  );

  var text = [
    "Dear Team,", "",
    intro, "",
    "Store: " + d.store + (d.storeCode ? " (" + d.storeCode + ")" : ""),
    "Circle: " + d.circle,
    "Month: " + d.month,
    "Submitted By: " + (d.submittedBy || "-"),
    "Email: " + (d.submitterEmail || "-"),
    "Review & Approve: " + (d.approveLink || "-"), "",
    instruction, "",
    "Regards,",
    "Store View — Dedicated Store Arrangement"
  ].join("\n");

  return { subject: subject, html: html, text: text };
}

/* ---------- Mail 2: to store user after review ---------- */
function reviewedMail(d) {
  var pending = (d.retakeCount || 0) + (d.checklistFlags || 0);
  var needsRetake = pending > 0;
  var subject = needsRetake
    ? "[Store View] Submission Reviewed — Retake Required · " + d.store + " · " + d.month
    : "[Store View] Submission Approved · " + d.store + " · " + d.month;

  var summaryRows = [[
    esc(d.store), esc(d.circle), esc(d.month),
    String(d.approvedCount || 0), String(pending)
  ]];

  var html = p("Dear " + esc(d.submittedBy || "Team") + ",") +
    p("Your store arrangement submission for " + esc(d.month) + " has been reviewed.") +
    table(["Store", "Circle", "Month", "Approved Photos", "Retake Pending"], summaryRows);

  var textLines = [
    "Dear " + (d.submittedBy || "Team") + ",", "",
    "Your store arrangement submission for " + d.month + " has been reviewed.", "",
    "Store: " + d.store,
    "Circle: " + d.circle,
    "Month: " + d.month,
    "Approved Photos: " + (d.approvedCount || 0),
    "Retake Pending: " + pending, ""
  ];

  if (needsRetake) {
    if (d.remarks && d.remarks.length) {
      html += p("The following sections require correction:");
      html += table(["Section", "Remark"], d.remarks.map(function (r) {
        return [esc(r.section), esc(r.remark || "-")];
      }));
      textLines.push("The following sections require correction:");
      d.remarks.forEach(function (r) {
        textLines.push("  - " + r.section + (r.remark ? " — " + r.remark : ""));
      });
      textLines.push("");
    }
    if (d.retakeLink) {
      html += p("Please re-upload only the pending sections using the link below. " +
                "Approved photos do not need to be submitted again.");
      html += "<p style=\"margin:18px 0\"><a href=\"" + escAttr(d.retakeLink) + "\" " +
        "style=\"background:" + NAVY + ";color:#ffffff;padding:11px 22px;border-radius:6px;" +
        "text-decoration:none;font-weight:bold;display:inline-block\">Re-upload Pending Photos</a></p>";
      html += p("Retake Link: <a href=\"" + escAttr(d.retakeLink) + "\">" + esc(d.retakeLink) + "</a>");
      textLines.push("Please re-upload only the pending sections using the link below. " +
                     "Approved photos do not need to be submitted again.", "",
                     "Retake Link: " + d.retakeLink, "");
    }
  } else {
    html += p("<b>All photos approved.</b> Your store arrangement is now live.");
    textLines.push("All photos approved. Your store arrangement is now live.", "");
    if (d.galleryLink) {
      html += p("View your store photos here: <a href=\"" + escAttr(d.galleryLink) + "\">" +
                esc(d.galleryLink) + "</a>");
      textLines.push("View your store photos here: " + d.galleryLink, "");
    }
  }

  html = wrapHtml(html + signOff());
  textLines.push("Regards,", "Store View — Dedicated Store Arrangement");

  return { subject: subject, html: html, text: textLines.join("\n") };
}

/* ---------- Mail 3: to admins, new registration request ---------- */
function registrationMail(d) {
  var subject = "[Store View] New Registration Request — " + (d.name || d.email) +
    " (" + (d.role || "-") + ")";
  var intro = "A new manager registration request has been received and is pending your approval. " +
    "The user will be able to log in only after you approve the request.";
  var rows = [[
    esc(d.name || "-"), esc(d.email || "-"), esc(d.role || "-"), esc(d.circles || "-"),
    d.approveLink
      ? "<a href=\"" + escAttr(d.approveLink) + "\" style=\"color:" + NAVY + ";font-weight:bold\">Review &amp; Approve</a>"
      : "-"
  ]];
  var html = wrapHtml(
    p("Dear Team,") + p(intro) +
    table(["Name", "Email", "Role Requested", "Circles", "Review Link"], rows) +
    p("Please open Admin Panel &rarr; Users &rarr; Pending Registration Requests to approve or reject this request. " +
      "You can adjust the role and circles before approving.") +
    signOff()
  );
  var text = [
    "Dear Team,", "", intro, "",
    "Name: " + (d.name || "-"),
    "Email: " + (d.email || "-"),
    "Role Requested: " + (d.role || "-"),
    "Circles: " + (d.circles || "-"),
    "Review & Approve: " + (d.approveLink || "-"), "",
    "Please open Admin Panel > Users > Pending Registration Requests to approve or reject this request.", "",
    "Regards,", "Store View — Dedicated Store Arrangement"
  ].join("\n");
  return { subject: subject, html: html, text: text };
}

/* ---------- Mail 4: to new manager, account approved ---------- */
function registrationApprovedMail(d) {
  var subject = "[Store View] Account Approved — You Can Now Log In";
  var intro = "Your Store View account has been approved. You can now log in with your official email ID " +
    "and the password you set during registration.";
  var rows = [[
    esc(d.name || "-"), esc(d.email || "-"), esc(d.role || "-"), esc(d.circles || "-")
  ]];
  var html = p("Dear " + esc(d.name || "Team") + ",") + p(intro) +
    table(["Name", "Email", "Role", "Circles"], rows);
  var textLines = [
    "Dear " + (d.name || "Team") + ",", "", intro, "",
    "Name: " + (d.name || "-"),
    "Email: " + (d.email || "-"),
    "Role: " + (d.role || "-"),
    "Circles: " + (d.circles || "-"), ""
  ];
  if (d.loginLink) {
    html += "<p style=\"margin:18px 0\"><a href=\"" + escAttr(d.loginLink) + "\" " +
      "style=\"background:" + NAVY + ";color:#ffffff;padding:11px 22px;border-radius:6px;" +
      "text-decoration:none;font-weight:bold;display:inline-block\">Log In to Store View</a></p>";
    html += p("Login Link: <a href=\"" + escAttr(d.loginLink) + "\">" + esc(d.loginLink) + "</a>");
    textLines.push("Login Link: " + d.loginLink, "");
  }
  html = wrapHtml(html + signOff());
  textLines.push("Regards,", "Store View — Dedicated Store Arrangement");
  return { subject: subject, html: html, text: textLines.join("\n") };
}

/* ---------- HTML helpers ---------- */
function wrapHtml(inner) {
  return "<div style=\"font-family:Arial,Helvetica,sans-serif;font-size:14px;color:#222;" +
    "line-height:1.55;max-width:680px\">" + inner + "</div>";
}

function p(content) {
  return "<p style=\"margin:0 0 14px\">" + content + "</p>";
}

function signOff() {
  return "<p style=\"margin:22px 0 0\">Regards,<br>" +
    "<b style=\"color:" + NAVY + "\">Store View — Dedicated Store Arrangement</b></p>";
}

function table(headers, rows) {
  var th = headers.map(function (h) {
    return "<th align=\"center\" style=\"background:" + TABLE_HEAD + ";color:#ffffff;" +
      "padding:8px 10px;text-align:center;font-weight:bold;font-size:13px;" +
      "font-family:Arial,Helvetica,sans-serif;border:1px solid " + TABLE_HEAD + "\">" +
      esc(h) + "</th>";
  }).join("");
  var trs = rows.map(function (row, i) {
    var bg = i % 2 ? "#f2f4f7" : "#ffffff";
    return "<tr>" + row.map(function (cell) {
      return "<td align=\"center\" style=\"background:" + bg + ";padding:8px 10px;" +
        "font-size:13px;font-family:Arial,Helvetica,sans-serif;color:#222;" +
        "text-align:center;border:1px solid #cfd6de;vertical-align:middle\">" +
        cell + "</td>";
    }).join("") + "</tr>";
  }).join("");
  return "<table cellpadding=\"0\" cellspacing=\"0\" style=\"border-collapse:collapse;" +
    "margin:0 0 16px;width:100%;font-family:Arial,Helvetica,sans-serif\">" +
    "<tr>" + th + "</tr>" + trs + "</table>";
}

function esc(v) {
  return String(v == null ? "" : v)
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function escAttr(v) {
  return esc(v).replace(/'/g, "&#39;");
}

function ok(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}
