-- Только общий ProcessReceipt. На аккаунт и вид оружия хранится первый оплаченный чек.
local Receipts={}
local accounts=setmetatable({},{__mode="k"})
local store
function Receipts.handler(db,id,product)
	return function(player,receipt)
		if product<=0 or receipt.ProductId~=product or receipt.PlayerId~=player.UserId
			or type(receipt.PurchaseId)~="string" or receipt.PurchaseId=="" then return false end
		local saved=db:UpdateAsync("u"..player.UserId,function(old)
			local record=old or {}
			record[id]=record[id] or receipt.PurchaseId
			return record
		end)
		if not saved or not saved[id] then return false end
		accounts[player]=saved
		player:SetAttribute("VerifiedGun_"..id,true)
		return true
	end
end

function Receipts.start(d)
	if not d.enabled then return end
	local registered={}
	for id,product in d.products do
		if product<=0 then continue end
		assert(not registered[product],"Повтор ProductId")
		registered[product]=true
		store=store or game:GetService("DataStoreService"):GetDataStore("DefenseReceipts_v1")
		task.spawn(function()
			while not _G.RegisterProductHandler do task.wait(.25) end
			_G.RegisterProductHandler(product,Receipts.handler(store,id,product))
		end)
	end
end

function Receipts.read(p,d)
	if not store then return {} end
	if accounts[p]==nil then
		-- Не заменяем данные пустой таблицей при недоступном хранилище.
		accounts[p]=false
		task.spawn(function()
			local ok,data=pcall(store.GetAsync,store,"u"..p.UserId)
			if not accounts[p] then accounts[p]=ok and (data or {}) or nil end
		end)
	end
	local saved=accounts[p]
	if not saved then return end
	local verified={}
	for id,product in d.products do
		if product>0 and type(saved[id])=="string" and saved[id]~="" then
			verified[id]=saved[id]
			p:SetAttribute("VerifiedGun_"..id,true)
		end
	end
	return verified
end
return Receipts
