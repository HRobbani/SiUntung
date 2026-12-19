import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:intl/intl.dart';

const teal = Color(0xFF12645E);
const bg = Color(0xFFF3F7F6);
final rp = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp', decimalDigits: 0);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DB.i.db;
  runApp(const SiUntung());
}

class DB {
  DB._();
  static final DB i = DB._();
  Database? _database;
  Future<Database> get db async {
    if (_database != null) return _database!;
    final dir = await getDatabasesPath();
    _database = await openDatabase(path.join(dir, 'siuntung.db'), version: 1,
      onCreate: (d, v) async {
        await d.execute('CREATE TABLE users(id INTEGER PRIMARY KEY, username TEXT UNIQUE, password TEXT, name TEXT, role TEXT)');
        await d.execute('CREATE TABLE products(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, category TEXT, buy_price REAL, sell_price REAL, stock INTEGER, min_stock INTEGER)');
        await d.execute('CREATE TABLE sales(id INTEGER PRIMARY KEY AUTOINCREMENT, created_at TEXT, total REAL, payment_method TEXT, paid REAL, change_amount REAL, user_id INTEGER)');
        await d.execute('CREATE TABLE sale_items(id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER, product_id INTEGER, qty INTEGER, price REAL, cost REAL)');
        await d.execute('CREATE TABLE cash_transactions(id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT, category TEXT, amount REAL, note TEXT, created_at TEXT, user_id INTEGER)');
        await d.execute('CREATE TABLE stock_movements(id INTEGER PRIMARY KEY AUTOINCREMENT, product_id INTEGER, type TEXT, qty INTEGER, note TEXT, created_at TEXT)');
        await d.insert('users', {'username':'kasir01','password':'123456','name':'Kasir SiUntung','role':'kasir'});
        await d.insert('users', {'username':'pemilik01','password':'123456','name':'Pemilik Usaha','role':'pemilik'});
        await d.insert('users', {'username':'admin','password':'admin123','name':'Administrator','role':'admin'});
        final samples = [
          ['Kopi Susu','Minuman',15000,30000,48,5],
          ['Roti Bakar','Makanan',9000,18000,25,5],
          ['Air Mineral','Minuman',3000,15000,60,10],
          ['Gula Aren (botol)','Bahan baku',6000,12000,3,5],
          ['Susu UHT (liter)','Bahan baku',10000,18000,6,10],
          ['Cup Plastik (pak)','Kemasan',4000,10000,2,4],
        ];
        for (final s in samples) {
          final id = await d.insert('products', {'name':s[0], 'category':s[1], 'buy_price':s[2], 'sell_price':s[3], 'stock':s[4], 'min_stock':s[5]});
          await d.insert('stock_movements', {'product_id':id,'type':'AWAL','qty':s[4],'note':'Stok awal','created_at':DateTime.now().toIso8601String()});
        }
      });
    return _database!;
  }
  Future<Map<String,Object?>?> login(String u, String p) async {
    final r = await (await db).query('users', where:'username=? AND password=?', whereArgs:[u.trim(),p]);
    return r.isEmpty ? null : r.first;
  }
  Future<List<Map<String,Object?>>> products() async => (await db).query('products',orderBy:'name');
  Future<List<Map<String,Object?>>> low() async => (await db).rawQuery('SELECT * FROM products WHERE stock<=min_stock ORDER BY stock');
  Future<Map<String,double>> summary() async {
    final d = await db;
    final a = (await d.rawQuery("SELECT COALESCE(SUM(total),0) v,COUNT(*) c FROM sales WHERE date(created_at)=date('now','localtime')")).first;
    final e = (await d.rawQuery("SELECT COALESCE(SUM(amount),0) v FROM cash_transactions WHERE type='EXPENSE' AND date(created_at)=date('now','localtime')")).first;
    final b = (await d.rawQuery("SELECT COALESCE(SUM(CASE WHEN type='INCOME' THEN amount ELSE -amount END),0) v FROM cash_transactions")).first;
    return {'sales':(a['v'] as num).toDouble(),'count':(a['c'] as num).toDouble(),'expense':(e['v'] as num).toDouble(),'balance':(b['v'] as num).toDouble()};
  }
  Future<void> saveProduct({int? id,required String name,required String category,required double buy,required double sell,required int stock,required int min}) async {
    final d=await db; final values={'name':name,'category':category,'buy_price':buy,'sell_price':sell,'stock':stock,'min_stock':min};
    if(id==null){final n=await d.insert('products',values);await d.insert('stock_movements',{'product_id':n,'type':'AWAL','qty':stock,'note':'Produk baru','created_at':DateTime.now().toIso8601String()});}
    else {await d.update('products',values,where:'id=?',whereArgs:[id]);}
  }
  Future<void> stockIn(int id,int qty) async {final d=await db;await d.transaction((t) async {await t.rawUpdate('UPDATE products SET stock=stock+? WHERE id=?',[qty,id]);await t.insert('stock_movements',{'product_id':id,'type':'MASUK','qty':qty,'note':'Penambahan stok','created_at':DateTime.now().toIso8601String()});});}
  Future<int> checkout(Map<int,int> cart,String method,double paid,int userId) async {
    final d=await db;
    return d.transaction((t) async {
      double total=0;final chosen=<Map<String,Object?>>[];
      for(final e in cart.entries){final rows=await t.query('products',where:'id=?',whereArgs:[e.key]);if(rows.isEmpty)throw Exception('Produk tidak ditemukan');final x=rows.first;if((x['stock'] as int)<e.value)throw Exception('Stok '+x['name'].toString()+' tidak mencukupi');total+=(x['sell_price'] as num).toDouble()*e.value;chosen.add({...x,'qty':e.value});}
      if(paid<total)throw Exception('Uang diterima kurang dari total');
      final now=DateTime.now().toIso8601String();
      final sid=await t.insert('sales',{'created_at':now,'total':total,'payment_method':method,'paid':paid,'change_amount':paid-total,'user_id':userId});
      for(final x in chosen){final q=x['qty'] as int;final id=x['id'] as int;await t.insert('sale_items',{'sale_id':sid,'product_id':id,'qty':q,'price':x['sell_price'],'cost':x['buy_price']});await t.rawUpdate('UPDATE products SET stock=stock-? WHERE id=?',[q,id]);await t.insert('stock_movements',{'product_id':id,'type':'KELUAR','qty':q,'note':'Penjualan #'+sid.toString(),'created_at':now});}
      await t.insert('cash_transactions',{'type':'INCOME','category':'Penjualan','amount':total,'note':'Penjualan #'+sid.toString()+' ('+method+')','created_at':now,'user_id':userId});
      return sid;
    });
  }
  Future<void> expense(double amount, String category, String note, int userId) async {
    await (await db).insert('cash_transactions', {
      'type': 'EXPENSE',
      'category': category,
      'amount': amount,
      'note': note,
      'created_at': DateTime.now().toIso8601String(),
      'user_id': userId,
    });
  }
  Future<List<Map<String,Object?>>> cashRows() async => (await db).query('cash_transactions',orderBy:'id DESC',limit:40);
  Future<Map<String,double>> report() async {
    final d=await db;
    final s=(await d.rawQuery('SELECT COALESCE(SUM(total),0) v FROM sales')).first;
    final g=(await d.rawQuery('SELECT COALESCE(SUM((price-cost)*qty),0) v FROM sale_items')).first;
    final e=(await d.rawQuery("SELECT COALESCE(SUM(amount),0) v FROM cash_transactions WHERE type='EXPENSE'")).first;
    final c=(await d.rawQuery('SELECT COUNT(*) v FROM sales')).first;
    return {'sales':(s['v'] as num).toDouble(),'gross':(g['v'] as num).toDouble(),'expense':(e['v'] as num).toDouble(),'net':(g['v'] as num).toDouble()-(e['v'] as num).toDouble(),'count':(c['v'] as num).toDouble()};
  }
  Future<List<Map<String,Object?>>> recent() async => (await db).query('sales',orderBy:'id DESC',limit:15);
}

class SiUntung extends StatelessWidget {
  const SiUntung({super.key});
  @override Widget build(BuildContext context)=>MaterialApp(title:'SiUntung',debugShowCheckedModeBanner:false,
    theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:teal),scaffoldBackgroundColor:bg,appBarTheme:const AppBarTheme(backgroundColor:teal,foregroundColor:Colors.white),inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:Colors.white,border:OutlineInputBorder(borderRadius:BorderRadius.circular(12)))),
    home:const Login());
}
class Login extends StatefulWidget {const Login({super.key});@override State<Login> createState()=>_LoginState();}
class _LoginState extends State<Login>{
  final u=TextEditingController(text:'kasir01'),p=TextEditingController(text:'123456');bool busy=false,hide=true;
  Future<void> go() async {setState(()=>busy=true);final x=await DB.i.login(u.text,p.text);if(!mounted)return;setState(()=>busy=false);if(x==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Nama pengguna atau kata sandi salah')));}else{Navigator.pushReplacement(context,MaterialPageRoute(builder:(_)=>Shell(user:x)));}}
  @override Widget build(BuildContext context)=>Scaffold(body:SafeArea(child:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(26),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:420),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
    const SizedBox(height:30),Container(width:88,height:88,decoration:BoxDecoration(shape:BoxShape.circle,color:teal.withOpacity(.1),border:Border.all(color:teal)),child:const Center(child:Text('SU',style:TextStyle(color:teal,fontSize:28,fontWeight:FontWeight.bold)))),
    const SizedBox(height:18),const Text('SiUntung',style:TextStyle(color:teal,fontSize:28,fontWeight:FontWeight.bold)),const Text('Masuk ke akun usaha'),const SizedBox(height:28),
    TextField(controller:u,decoration:const InputDecoration(labelText:'Nama pengguna',prefixIcon:Icon(Icons.person_outline))),const SizedBox(height:12),
    TextField(controller:p,obscureText:hide,decoration:InputDecoration(labelText:'Kata sandi',prefixIcon:const Icon(Icons.lock_outline),suffixIcon:IconButton(onPressed:()=>setState(()=>hide=!hide),icon:Icon(hide?Icons.visibility:Icons.visibility_off)))),const SizedBox(height:20),
    SizedBox(width:double.infinity,height:48,child:FilledButton(onPressed:busy?null:go,child:busy?const CircularProgressIndicator(color:Colors.white):const Text('MASUK',style:TextStyle(fontWeight:FontWeight.bold)))),
    const SizedBox(height:12),const Text('Demo kasir: kasir01 / 123456',style:TextStyle(fontSize:12,color:Colors.black54)),const Text('Pemilik: pemilik01 / 123456  |  Admin: admin / admin123',textAlign:TextAlign.center,style:TextStyle(fontSize:11,color:Colors.black45))
  ]))))));
}

class Shell extends StatefulWidget {final Map<String,Object?> user;const Shell({super.key,required this.user});@override State<Shell> createState()=>_ShellState();}
class _ShellState extends State<Shell>{
  int idx=0;bool get cashier=>widget.user['role']=='kasir';
  @override Widget build(BuildContext context){
    final allowed=cashier?[0,1,2]:[0,1,2,3,4];final active=allowed.contains(idx)?idx:0;
    final pages=<Widget>[Home(user:widget.user,onGo:(v)=>setState(()=>idx=v)),POS(user:widget.user),Stock(user:widget.user),Cash(user:widget.user),Reports(user:widget.user)];
    const labels=['Beranda','Kasir','Stok','Kas','Laporan'];const icons=[Icons.home_outlined,Icons.point_of_sale,Icons.inventory_2_outlined,Icons.account_balance_wallet_outlined,Icons.bar_chart_outlined];
    return Scaffold(appBar:AppBar(title:Text(labels[active],style:const TextStyle(fontWeight:FontWeight.bold)),actions:[IconButton(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const Alerts())),icon:const Icon(Icons.notifications_none)),PopupMenuButton(onSelected:(v){if(v=='out')Navigator.pushAndRemoveUntil(context,MaterialPageRoute(builder:(_)=>const Login()),(_)=>false);},itemBuilder:(_)=>[PopupMenuItem(value:'out',child:Text('Keluar • '+widget.user['name'].toString()))])]),
      body:IndexedStack(index:active,children:pages),
      bottomNavigationBar:NavigationBar(selectedIndex:allowed.indexOf(active),onDestinationSelected:(v)=>setState(()=>idx=allowed[v]),destinations:[for(final i in allowed)NavigationDestination(icon:Icon(icons[i]),label:labels[i])]));
  }
}

class Home extends StatefulWidget {final Map<String,Object?> user;final ValueChanged<int> onGo;const Home({super.key,required this.user,required this.onGo});@override State<Home> createState()=>_HomeState();}
class _HomeState extends State<Home>{Map<String,double>? data;List<Map<String,Object?>> low=[];Future<void> load()async{final a=await DB.i.summary();final b=await DB.i.low();if(mounted)setState((){data=a;low=b;});}@override void initState(){super.initState();load();}
@override Widget build(BuildContext context){final d=data;return RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
Text('Halo, '+widget.user['name'].toString()+' 👋',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),const Text('Ringkasan usaha hari ini',style:TextStyle(color:Colors.black54)),const SizedBox(height:14),
GridView.count(crossAxisCount:2,shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:1.65,children:[
TileMetric('Omzet hari ini',rp.format(d?['sales']??0),Icons.trending_up),TileMetric('Transaksi',(d?['count']??0).toInt().toString(),Icons.receipt_long),TileMetric('Pengeluaran',rp.format(d?['expense']??0),Icons.payments_outlined),TileMetric('Saldo kas',rp.format(d?['balance']??0),Icons.account_balance_wallet_outlined)]),
const SizedBox(height:18),const Text('Akses cepat',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16)),const SizedBox(height:8),
Row(children:[Expanded(child:ActionTile('Transaksi Baru',Icons.point_of_sale,()=>widget.onGo(1))),const SizedBox(width:8),Expanded(child:ActionTile('Kelola Stok',Icons.inventory_2,()=>widget.onGo(2)))]),
const SizedBox(height:18),const Text('Peringatan stok',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
if(low.isEmpty)const Card(child:ListTile(leading:Icon(Icons.check_circle,color:teal),title:Text('Semua stok dalam kondisi aman'))),
...low.map((x)=>Card(color:const Color(0xFFFFF1C7),child:ListTile(dense:true,leading:const Icon(Icons.warning_amber,color:Colors.orange),title:Text(x['name'].toString()),subtitle:Text('Sisa '+x['stock'].toString()+' • Minimum '+x['min_stock'].toString())))),
const SizedBox(height:8),const Text('Data tersimpan di perangkat (offline).',style:TextStyle(fontSize:11,color:Colors.black45))
]));}}
class TileMetric extends StatelessWidget{final String label,value;final IconData icon;const TileMetric(this.label,this.value,this.icon,{super.key});@override Widget build(BuildContext context)=>Card(elevation:0,child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Icon(icon,color:teal),Text(value,style:const TextStyle(fontWeight:FontWeight.bold,fontSize:16),maxLines:1,overflow:TextOverflow.ellipsis),Text(label,style:const TextStyle(color:Colors.black54,fontSize:11))])));}
class ActionTile extends StatelessWidget{final String text;final IconData icon;final VoidCallback tap;const ActionTile(this.text,this.icon,this.tap,{super.key});@override Widget build(BuildContext context)=>Card(elevation:0,child:InkWell(onTap:tap,borderRadius:BorderRadius.circular(12),child:Padding(padding:const EdgeInsets.all(16),child:Column(children:[Icon(icon,color:teal),const SizedBox(height:6),Text(text,style:const TextStyle(fontWeight:FontWeight.w600))]))));}

class POS extends StatefulWidget{final Map<String,Object?> user;const POS({super.key,required this.user});@override State<POS> createState()=>_POSState();}
class _POSState extends State<POS>{List<Map<String,Object?>> items=[];final cart=<int,int>{};final search=TextEditingController();String method='Tunai';@override void initState(){super.initState();load();}Future<void> load()async{items=await DB.i.products();if(mounted)setState((){});}double get total{double v=0;for(final x in items){v+=(x['sell_price'] as num).toDouble()*(cart[x['id']]??0);}return v;}
Future<void> pay()async{if(cart.isEmpty)return;final paid=TextEditingController(text:total.toStringAsFixed(0));final amount=total;final v=await showDialog<double>(context:context,builder:(c)=>AlertDialog(title:const Text('Pembayaran'),content:Column(mainAxisSize:MainAxisSize.min,children:[Text('Total: '+rp.format(amount),style:const TextStyle(fontWeight:FontWeight.bold)),const SizedBox(height:10),DropdownButtonFormField<String>(value:method,decoration:const InputDecoration(labelText:'Metode bayar'),items:['Tunai','QRIS','Transfer'].map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),onChanged:(x){if(x!=null)setState(()=>method=x);}),TextField(controller:paid,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Uang diterima'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Batal')),FilledButton(onPressed:()=>Navigator.pop(c,double.tryParse(paid.text)??0),child:const Text('Bayar'))]));if(v==null)return;
try{final id=await DB.i.checkout(cart,method,v,widget.user['id'] as int);if(!mounted)return;final change=v-amount;setState(()=>cart.clear());await load();showDialog(context:context,builder:(c)=>AlertDialog(title:const Text('Transaksi berhasil'),content:Text('Nomor transaksi #'+id.toString()+'\nTotal: '+rp.format(amount)+'\nKembalian: '+rp.format(change)),actions:[FilledButton(onPressed:()=>Navigator.pop(c),child:const Text('Selesai'))]));}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString().replaceFirst('Exception: ',''))));}}
@override Widget build(BuildContext context){final q=search.text.toLowerCase();final shown=items.where((x)=>x['name'].toString().toLowerCase().contains(q)).toList();return Column(children:[
Padding(padding:const EdgeInsets.all(14),child:TextField(controller:search,onChanged:(_)=>setState((){}),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Cari produk...'))),
Expanded(child:ListView(padding:const EdgeInsets.symmetric(horizontal:12),children:shown.map((x){final id=x['id'] as int;final qty=cart[id]??0;return Card(elevation:0,child:ListTile(title:Text(x['name'].toString(),style:const TextStyle(fontWeight:FontWeight.w600)),subtitle:Text('Stok: '+x['stock'].toString()),leading:const CircleAvatar(backgroundColor:Color(0xFFE2F0EE),child:Icon(Icons.local_cafe,color:teal)),trailing:Wrap(crossAxisAlignment:WrapCrossAlignment.center,children:[Text(rp.format(x['sell_price']),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:12)),IconButton(onPressed:qty>0?()=>setState(()=>cart[id]=qty-1):null,icon:const Icon(Icons.remove_circle_outline)),Text(qty.toString()),IconButton(onPressed:()=>setState(()=>cart[id]=qty+1),icon:const Icon(Icons.add_circle,color:teal))])));}).toList())),
Container(color:Colors.white,padding:const EdgeInsets.all(16),child:Column(children:[Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('Total',style:TextStyle(fontWeight:FontWeight.bold)),Text(rp.format(total),style:const TextStyle(color:teal,fontWeight:FontWeight.bold,fontSize:22))]),const SizedBox(height:10),SizedBox(width:double.infinity,height:48,child:FilledButton(onPressed:cart.isEmpty?null:pay,child:const Text('BAYAR & SIMPAN TRANSAKSI')))]))
]);}}

class Stock extends StatefulWidget{final Map<String,Object?> user;const Stock({super.key,required this.user});@override State<Stock> createState()=>_StockState();}
class _StockState extends State<Stock>{List<Map<String,Object?>> items=[];final search=TextEditingController();bool get canEdit=>widget.user['role']!='kasir';@override void initState(){super.initState();load();}Future<void> load()async{items=await DB.i.products();if(mounted)setState((){});}
Future<void> edit([Map<String,Object?>? x])async{final n=TextEditingController(text:x?['name']?.toString()??'');final c=TextEditingController(text:x?['category']?.toString()??'Umum');final b=TextEditingController(text:x?['buy_price']?.toString()??'0');final s=TextEditingController(text:x?['sell_price']?.toString()??'0');final st=TextEditingController(text:x?['stock']?.toString()??'0');final m=TextEditingController(text:x?['min_stock']?.toString()??'5');final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(x==null?'Tambah Produk':'Edit Produk'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:n,decoration:const InputDecoration(labelText:'Nama produk')),TextField(controller:c,decoration:const InputDecoration(labelText:'Kategori')),TextField(controller:b,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Harga modal')),TextField(controller:s,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Harga jual')),TextField(controller:st,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Stok')),TextField(controller:m,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Stok minimum'))])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Batal')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Simpan'))]));if(ok==true&&n.text.trim().isNotEmpty){await DB.i.saveProduct(id:x?['id'] as int?,name:n.text.trim(),category:c.text,buy:double.tryParse(b.text)??0,sell:double.tryParse(s.text)??0,stock:int.tryParse(st.text)??0,min:int.tryParse(m.text)??0);await load();}}
Future<void> addStock(Map<String,Object?> x)async{final q=TextEditingController();final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text('Stok masuk: '+x['name'].toString()),content:TextField(controller:q,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Jumlah masuk')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Batal')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Simpan'))]));final v=int.tryParse(q.text)??0;if(ok==true&&v>0){await DB.i.stockIn(x['id'] as int,v);await load();}}
@override Widget build(BuildContext context){final q=search.text.toLowerCase();final shown=items.where((x)=>x['name'].toString().toLowerCase().contains(q)).toList();return Column(children:[Padding(padding:const EdgeInsets.all(14),child:TextField(controller:search,onChanged:(_)=>setState((){}),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Cari produk...'))),Expanded(child:RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.symmetric(horizontal:12),children:shown.map((x){final low=(x['stock'] as int)<=(x['min_stock'] as int);return Card(elevation:0,child:ListTile(title:Text(x['name'].toString(),style:const TextStyle(fontWeight:FontWeight.w600)),subtitle:Text('Jual '+rp.format(x['sell_price'])+' • Modal '+rp.format(x['buy_price'])),leading:CircleAvatar(backgroundColor:low?const Color(0xFFFFF1C7):const Color(0xFFE2F0EE),child:Icon(Icons.inventory_2,color:low?Colors.orange:teal)),trailing:Wrap(crossAxisAlignment:WrapCrossAlignment.center,children:[Text(x['stock'].toString(),style:TextStyle(fontWeight:FontWeight.bold,color:low?Colors.red:teal)),if(canEdit)PopupMenuButton<String>(onSelected:(v){if(v=='edit')edit(x);if(v=='in')addStock(x);},itemBuilder:(_)=>[const PopupMenuItem(value:'edit',child:Text('Edit produk')),const PopupMenuItem(value:'in',child:Text('Stok masuk'))])])));}).toList()))),if(canEdit)Padding(padding:const EdgeInsets.all(12),child:SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Tambah Produk'))))]);}}

class Cash extends StatefulWidget{final Map<String,Object?> user;const Cash({super.key,required this.user});@override State<Cash> createState()=>_CashState();}
class _CashState extends State<Cash>{List<Map<String,Object?>> rows=[];Map<String,double>? summary;@override void initState(){super.initState();load();}Future<void> load()async{final r=await DB.i.cashRows();final s=await DB.i.summary();if(mounted)setState((){rows=r;summary=s;});}
Future<void> add()async{final a=TextEditingController();final n=TextEditingController();String cat='Bahan baku';final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,sd)=>AlertDialog(title:const Text('Catat Pengeluaran'),content:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButtonFormField<String>(value:cat,decoration:const InputDecoration(labelText:'Kategori'),items:['Bahan baku','Operasional','Listrik & air','Sewa','Lainnya'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>sd(()=>cat=v??cat)),TextField(controller:a,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Nominal')),TextField(controller:n,decoration:const InputDecoration(labelText:'Catatan'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Batal')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Simpan'))])));final v=double.tryParse(a.text)??0;if(ok==true&&v>0){await DB.i.expense(v,cat,n.text,widget.user['id'] as int);await load();}}
@override Widget build(BuildContext context)=>RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[Card(elevation:0,child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Saldo kas saat ini',style:TextStyle(color:Colors.black54)),Text(rp.format(summary?['balance']??0),style:const TextStyle(fontSize:25,fontWeight:FontWeight.bold,color:teal)),const SizedBox(height:10),SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:add,icon:const Icon(Icons.add),label:const Text('Catat Pengeluaran')))]))),const SizedBox(height:12),const Text('Riwayat kas',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16)),...rows.map((x){final inc=x['type']=='INCOME';return Card(elevation:0,child:ListTile(leading:Icon(inc?Icons.south_west:Icons.north_east,color:inc?teal:Colors.red),title:Text(x['category'].toString()),subtitle:Text(x['note'].toString()),trailing:Text((inc?'+':'-')+rp.format(x['amount']),style:TextStyle(color:inc?teal:Colors.red,fontWeight:FontWeight.bold))));})]));}

class Reports extends StatefulWidget{final Map<String,Object?> user;const Reports({super.key,required this.user});@override State<Reports> createState()=>_ReportsState();}
class _ReportsState extends State<Reports>{Map<String,double>? d;List<Map<String,Object?>> sales=[];@override void initState(){super.initState();load();}Future<void> load()async{final a=await DB.i.report();final b=await DB.i.recent();if(mounted)setState((){d=a;sales=b;});}
@override Widget build(BuildContext context)=>RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[const Text('Ringkasan laporan keseluruhan',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16)),const SizedBox(height:8),TileMetric('Pendapatan penjualan',rp.format(d?['sales']??0),Icons.point_of_sale),TileMetric('Laba kotor',rp.format(d?['gross']??0),Icons.trending_up),TileMetric('Total pengeluaran',rp.format(d?['expense']??0),Icons.payments_outlined),TileMetric('Estimasi laba bersih',rp.format(d?['net']??0),Icons.account_balance),const SizedBox(height:10),Text('Jumlah transaksi: '+(d?['count']??0).toInt().toString()),const SizedBox(height:16),const Text('Transaksi terbaru',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16)),...sales.map((x)=>Card(elevation:0,child:ListTile(leading:const Icon(Icons.receipt_long,color:teal),title:Text('Transaksi #'+x['id'].toString()),subtitle:Text(x['payment_method'].toString()),trailing:Text(rp.format(x['total']),style:const TextStyle(fontWeight:FontWeight.bold))))) ]));}

class Alerts extends StatefulWidget{const Alerts({super.key});@override State<Alerts> createState()=>_AlertsState();}
class Alerts extends StatefulWidget {
  const Alerts({super.key});
  @override
  State<Alerts> createState() => _AlertsState();
}

class _AlertsState extends State<Alerts> {
  List<Map<String, Object?>> rows = [];

  @override
  void initState() {
    super.initState();
    DB.i.low().then((value) {
      if (mounted) setState(() => rows = value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (rows.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.check_circle, color: teal),
                title: Text('Tidak ada peringatan stok'),
              ),
            ),
          ...rows.map(
            (item) => Card(
              color: const Color(0xFFFFF1C7),
              child: ListTile(
                leading: const Icon(Icons.warning_amber, color: Colors.orange),
                title: Text('${item['name']} menipis'),
                subtitle: Text(
                  'Sisa ${item['stock']} • Minimum ${item['min_stock']}',
                ),
              ),
            ),
          ),
          const Card(
            child: ListTile(
              leading: Icon(Icons.info_outline, color: teal),
              title: Text('Mode offline aktif'),
              subtitle: Text('Data disimpan di perangkat ini.'),
            ),
          ),
        ],
      ),
    );
  }
}
