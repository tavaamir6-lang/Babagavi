export default {
  async fetch(request, env) {
    const cors = {
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "POST, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type, X-App-Code",
      "Content-Type": "application/json; charset=utf-8"
    };
    if (request.method === "OPTIONS") return new Response(null, { headers: cors });
    if (request.method !== "POST") return Response.json({ error: "Method not allowed" }, { status: 405, headers: cors });
    if (!env.OPENAI_API_KEY || !env.APP_ACCESS_CODE) return Response.json({ error: "سرور هنوز تنظیم نشده است." }, { status: 503, headers: cors });
    if (request.headers.get("X-App-Code") !== env.APP_ACCESS_CODE) return Response.json({ error: "کد دسترسی اشتباه است." }, { status: 401, headers: cors });
    try {
      const body = await request.json();
      const message = String(body.message || "").trim();
      const context = String(body.context || "").slice(0, 12000);
      if (!message) return Response.json({ error: "پیام خالی است." }, { status: 400, headers: cors });
      const response = await fetch("https://api.openai.com/v1/responses", {
        method: "POST",
        headers: {
          "Authorization": "Bearer " + env.OPENAI_API_KEY,
          "Content-Type": "application/json"
        },
        body: JSON.stringify({
          model: "gpt-6.3-astra",
          instructions: "تو دستیار فارسی اپ حسابداری بستنی‌فروشی بابایی هستی. با فارسی روان و کوتاه جواب بده. فقط بر اساس داده‌های ارسالی پاسخ بده؛ اگر داده‌ای نیست صریح بگو. محاسبات مالی را دقیق انجام بده. هیچ پرداخت، تغییر موجودی یا فاکتوری را خودت ثبت‌شده اعلام نکن؛ این نسخه فقط پاسخ‌گو و تحلیل‌گر است و عملیات مالی باید در خود اپ تأیید و ثبت شود. اطلاعات مشتری محرمانه است و فقط برای پاسخ به صاحب اپ استفاده می‌شود.",
          input: "اطلاعات فعلی برنامه:\n" + context + "\n\nدرخواست کاربر:\n" + message
        })
      });
      const data = await response.json();
      if (!response.ok) return Response.json({ error: data.error?.message || "خطا از سرویس هوش مصنوعی" }, { status: 502, headers: cors });
      let answer = data.output_text || "";
      if (!answer && Array.isArray(data.output)) {
        answer = data.output.flatMap(x => x.content || []).filter(x => x.type === "output_text").map(x => x.text).join("\n");
      }
      return Response.json({ answer: answer || "پاسخی دریافت نشد." }, { headers: cors });
    } catch (e) {
      return Response.json({ error: "ارتباط با دستیار برقرار نشد." }, { status: 500, headers: cors });
    }
  }
};