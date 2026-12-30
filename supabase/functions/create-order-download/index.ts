import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";
const headers={"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS"};
Deno.serve(async (req:Request)=>{
 if(req.method==="OPTIONS")return new Response("ok",{headers});
 if(req.method!=="POST")return new Response(JSON.stringify({error:"Method not allowed"}),{status:405,headers:{...headers,"Content-Type":"application/json"}});
 const token=(req.headers.get("Authorization")||"").replace(/^Bearer\s+/i,"");
 if(!token)return new Response(JSON.stringify({error:"Authentication required"}),{status:401,headers:{...headers,"Content-Type":"application/json"}});
 const url=Deno.env.get("SUPABASE_URL"),key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
 if(!url||!key)return new Response(JSON.stringify({error:"Server not configured"}),{status:503,headers:{...headers,"Content-Type":"application/json"}});
 const admin=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
 const {data:auth,error:authError}=await admin.auth.getUser(token);
 if(authError||!auth.user)return new Response(JSON.stringify({error:"Invalid session"}),{status:401,headers:{...headers,"Content-Type":"application/json"}});
 let body:{order_id?:unknown};try{body=await req.json()}catch{return new Response(JSON.stringify({error:"Invalid request"}),{status:400,headers:{...headers,"Content-Type":"application/json"}})}
 const id=typeof body.order_id==="string"?body.order_id:"";
 if(!id)return new Response(JSON.stringify({error:"Order ID required"}),{status:400,headers:{...headers,"Content-Type":"application/json"}});
 const {data:order,error:orderError}=await admin.from("marketplace_orders").select("id,product_id").eq("id",id).eq("buyer_id",auth.user.id).in("status",["paid","delivered"]).maybeSingle();
 if(orderError||!order)return new Response(JSON.stringify({error:"Заказ не найден или оплата ещё не подтверждена."}),{status:403,headers:{...headers,"Content-Type":"application/json"}});
 const {data:product,error:productError}=await admin.from("marketplace_products").select("file_path,file_name").eq("id",order.product_id).maybeSingle();
 if(productError||!product?.file_path)return new Response(JSON.stringify({error:"Файл для этого товара не прикреплён."}),{status:404,headers:{...headers,"Content-Type":"application/json"}});
 const {data:signed,error:signedError}=await admin.storage.from("devora-private").createSignedUrl(product.file_path,60);
 if(signedError||!signed?.signedUrl)return new Response(JSON.stringify({error:"Не удалось создать ссылку на файл."}),{status:500,headers:{...headers,"Content-Type":"application/json"}});
 return new Response(JSON.stringify({url:signed.signedUrl,file_name:product.file_name}),{status:200,headers:{...headers,"Content-Type":"application/json"}});
});
