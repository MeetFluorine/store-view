/**
 * Store View — email notifications (free, sends from your Gmail).
 *
 * SETUP (one time, ~2 minutes):
 * 1. script.google.com -> New project -> paste this whole file.
 * 2. Deploy -> New deployment -> type "Web app".
 *    Execute as: Me | Who has access: Anyone. Deploy, authorize.
 * 3. Copy the Web App URL (https://script.google.com/macros/s/.../exec).
 * 4. Paste it in index.html as NOTIFY_WEBHOOK_URL and push/merge.
 *    (Ya Jarvis ko URL bhej do, wo daal dega.)
 *
 * Events from the site:
 *  - submitted           -> TO Circle Head, CC AM + Admin (CH na ho to TO Admin)
 *  - reviewed            -> TO store user, CC CH / AM / Admin: approved count + retake link
 *  - retake_resubmitted  -> CH / AM / Admin: dobara review link
 */

function doPost(e) {
  try {
    var d = JSON.parse(e.postData.contents);
    var to = (d.to || []).filter(function (x) { return x; }).join(",");
    var cc = (d.cc || []).filter(function (x) { return x; }).join(",");
    if (!to) return ok({ skipped: "no recipients" });

    var subject = "", lines = [];
    if (d.type === "submitted") {
      subject = "[Store View] New submission to approve — " + d.store +
                " (" + d.circle + ") · " + d.month;
      lines = [
        "Dear Team,", "",
        d.submittedBy + " (" + (d.submitterEmail || "") + ") ne " + d.store +
          " (" + d.storeCode + ", " + d.circle + " circle) ki checklist + photos " +
          d.month + " ke liye submit ki hain.", "",
        "Review / approve karne ke liye yahan click karo:",
        d.approveLink, "",
        "Sahi photos Approve karo, galat wali Retake mark karo — store user ko retake link auto mail ho jayega."
      ];
    } else if (d.type === "retake_resubmitted") {
      subject = "[Store View] Retake resubmitted — " + d.store +
                " (" + d.circle + ") · " + d.month;
      lines = [
        "Dear Team,", "",
        d.store + " (" + d.storeCode + ", " + d.circle + " circle) ne retake photos " +
          d.month + " ke liye dobara submit kar di hain.", "",
        "Dobara review karne ke liye yahan click karo:",
        d.approveLink
      ];
    } else if (d.type === "reviewed") {
      var pending = (d.retakeCount || 0) + (d.checklistFlags || 0);
      subject = pending > 0
        ? "[Store View] Photos reviewed — retake needed · " + d.store + " · " + d.month
        : "[Store View] Submission approved ✓ · " + d.store + " · " + d.month;
      lines = [
        "Dear " + (d.submittedBy || "Team") + ",", "",
        "Aapki " + d.store + " (" + d.circle + " circle) submission " + d.month +
          " review ho gayi hai.",
        "Approved photos: " + (d.approvedCount || 0) +
          (pending > 0
            ? " · Retake / correction pending: " + pending
            : " · Sab approved hai, site par live hai ✓"), ""
      ];
      if (d.remarks && d.remarks.length) {
        lines.push("Correction remarks:");
        d.remarks.forEach(function (r) {
          lines.push("  • " + r.section + (r.remark ? " — " + r.remark : ""));
        });
        lines.push("");
      }
      if (pending > 0 && d.retakeLink) {
        lines.push("Sirf pending sections ki photo dobara bhejne ke liye is link par click karo:",
                   d.retakeLink, "",
                   "Baaki approved photos dobara bhejne ki zaroorat nahi hai.");
      } else if (d.galleryLink) {
        lines.push("Apne store ki live photos yahan dekho:", d.galleryLink);
      }
    } else {
      return ok({ skipped: "unknown type" });
    }

    var mail = { to: to, subject: subject, body: lines.join("\n") };
    if (cc) mail.cc = cc;
    MailApp.sendEmail(mail);
    return ok({ sent: true, to: to, cc: cc });
  } catch (err) {
    return ok({ error: String(err) });
  }
}

function ok(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}
