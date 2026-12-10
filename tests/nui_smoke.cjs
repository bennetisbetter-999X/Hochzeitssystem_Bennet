const assert = require('node:assert/strict');
const { chromium } = require('playwright');

(async () => {
  const browser = await chromium.launch({
    ...(process.env.CHROMIUM ? {executablePath:process.env.CHROMIUM}:{}),args:['--no-sandbox']
  });
  const errors = [], calls = [];
  const page = await browser.newPage({viewport:{width:1280,height:720}});
  try {
    page.on('pageerror', err => errors.push(err.message));
    await page.addInitScript(() => { window.GetParentResourceName = () => 'wedding-qa'; });
    await page.route('https://wedding-qa/**', async route => {
      const request=route.request();
      calls.push({url:request.url().split('/').pop(),body:request.postDataJSON()});
      await route.fulfill({status:200,json:{ok:true},headers:{'Access-Control-Allow-Origin':'*'}});
    });
    await page.goto(process.env.NUI_URL || 'http://127.0.0.1:8767/index.html');
    const send = payload => page.evaluate(payload => {
      window.dispatchEvent(new MessageEvent('message',{data:payload}));
    }, payload);
    const heading=page.locator('#heading'), panel=page.locator('#panel');
    const rings=[
      {id:'silber',name:'Silber',cost:750},
      {id:'gold',name:'Gold',cost:1500},
      {id:'rose',name:'Rosé',cost:2200}
    ];
    const doc={number:'RO-123456',date:'15.07.2026 20:06 UTC',staff:'Alter Eintrag',
      place:'Alter Eintrag',afterA:'Robin Beispiel',afterB:'Alex Muster',
      birthA:'09.09.1990',birthB:'10.10.1991',signedA:'Robin Beispiel',signedB:'Alex Muster',
      template:'skyline'};
    assert.equal(await panel.isVisible(),false);
    assert.equal(await page.locator('html').evaluate(x=>getComputedStyle(x).visibility),'hidden');

    await send({screen:'shop',data:{rings}});
    assert.equal(await heading.textContent(),'Eheringe');
    assert.deepEqual(await page.locator('.ring h2').allTextContents(),rings.map(r=>r.name));
    await page.locator('.ring-photo').evaluateAll(imgs=>Promise.all(imgs.map(img=>img.decode())));
    assert.equal(await page.locator('.ring-photo').count(),3);
    const [regular, semibold] = await page.evaluate(async () => {
      const test=await Promise.all([document.fonts.load('400 16px "Standesamt UI"'),document.fonts.load('600 16px "Standesamt UI"')]);
      return test.map(group=>group.some(font=>font.status==='loaded'));
    });
    assert.ok(regular && semibold,'both bundled typefaces load');
    if(process.env.SHOTS)await page.screenshot({path:process.env.SHOTS+'/juwelier.png',omitBackground:true});
    await page.getByRole('button',{name:'Silber ansehen'}).click();
    await page.getByRole('heading',{name:'Silber',exact:true,level:1}).waitFor();
    assert.equal(calls.at(-1).body.ring,'silber');
    await page.keyboard.press('Escape');
    await page.getByRole('heading',{name:'Eheringe'}).waitFor();
    assert.equal(calls.at(-1).body.ring,false);
    await page.getByRole('button',{name:'Gold kaufen für 1.500 $'}).click();
    assert.equal(calls.at(-1).body.value,'gold');
    await page.getByRole('button',{name:'Schließen',exact:true}).click();
    assert.equal(calls.at(-1).url,'dismiss');

    await send({screen:'hub',data:{hasCertificate:true,hasRing:true,ringWorn:false}});
    assert.equal(await heading.textContent(),'Eheinformationen');
    assert.equal(await heading.evaluate(x=>getComputedStyle(x).textAlign),'center');
    if(process.env.SHOTS)await page.screenshot({path:process.env.SHOTS+'/standesamt.png',omitBackground:true});
    await page.getByRole('button',{name:'Ehestatus',exact:true}).click();
    assert.equal(calls.at(-1).body.action,'newCeremony');

    await send({screen:'certificate',data:doc});
    const field = (name) => page.locator('.certificate-details > div').filter({has:page.getByText(name,{exact:true})}).locator('dd').textContent();
    assert.equal(await field('Urkundennummer'),'/');
    assert.equal(await field('Trauort'),'San Andreas');
    assert.equal(await field('Trauung durch'),'Standesamt, San Andreas');
    assert.equal(await field('Traudatum'),'15.07.2026, 22:06 Uhr');
    assert.equal(await field('Ausgestellt von'),'Department of Justice');
    assert.equal(await page.locator('.certificate-party').count(),2);
    assert.equal(await page.locator('.certificate-signature').count(),2);
    if(process.env.SHOTS)await page.screenshot({path:process.env.SHOTS+'/urkunde.png',omitBackground:true});
    await send({screen:'certificate',data:{...doc,date:'falscher Rückfallwert',dateTimestamp:Date.UTC(2026,11,15,23,4)/1000}});
    assert.equal(await field('Traudatum'),'16.12.2026, 00:04 Uhr');

    await send({screen:'hide'});
    await send({statePost:'Robin Beispiel und Alex Muster haben geheiratet. Glückwunsch!'});
    assert.equal(await page.locator('#state-post').isVisible(),true);
    assert.equal(await panel.isVisible(),false);
    assert.equal(await page.locator('#state-post').evaluate(x=>getComputedStyle(x).pointerEvents),'none');
    await send({toast:'Ihr seid bereits miteinander verheiratet.'});
    assert.equal(await page.locator('#toast-text').textContent(),'Ihr seid bereits miteinander verheiratet.');
    assert.equal(await page.locator('#toast').isVisible(),true);
    if(process.env.SHOTS)await page.screenshot({path:process.env.SHOTS+'/meldungen.png',omitBackground:true});

    await page.setViewportSize({width:360,height:640});
    await send({screen:'shop',data:{rings}});
    assert.equal(await panel.evaluate(x=>x.scrollWidth<=x.clientWidth+1),true,'no narrow-width horizontal scrolling');
    assert.deepEqual(errors,[]);
    console.log('NUI smoke OK: asset loading, shop, preview, purchase, close, hub, certificate (winter/summer), notices, narrow layout');
  } finally { await browser.close(); }
})().catch(err=>{console.error(err);process.exitCode=1;});
